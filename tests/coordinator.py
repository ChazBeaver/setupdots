"""Run the real coordinator with local repos and stubbed OS/owner commands."""
import fcntl
import json
import os
from pathlib import Path
import pty
import select
import shutil
import signal
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
NAMES = ['appdots', 'wikinotes', 'hyprdots', 'agentdots', 'omarchy-theme-vault']


class CoordinatorTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.repos = self.root / 'repos'
        self.system = self.root / 'system'
        marker = self.system / 'usr/share/omarchy/default/hypr/bootstrap.lua'
        marker.parent.mkdir(parents=True)
        marker.touch()
        self.env = dict(os.environ, PATH=f'{self.bin}:{os.environ["PATH"]}',
                        XDG_STATE_HOME=str(self.root / 'state'), SETUPDOTS_REPOSITORY_ROOT=str(self.repos),
                        SETUPDOTS_REGISTRY_FILE=str(self.root / 'registry'),
                        SETUPDOTS_SYSTEM_ROOT=str(self.system), SETUPDOTS_USER_ROOT=str(self.root / 'user'),
                        TRACE=str(self.root / 'trace'))
        for key in ('FAIL_STAGE', 'HOLD_STAGE', 'QUERY_FAIL', 'UPDATES', 'PLATFORM', 'UPDATE_CODE', 'MAKE_REBOOT',
                    'LIST_PROFILES', 'LIST_GROUPS', 'LIST_EXIT', 'LIST_GARBAGE', 'LIST_HANG', 'EXPECT_ATTENDED'):
            self.env.pop(key, None)
        self.script('uname', '[[ "$1" != -s ]] || { echo "${PLATFORM:-Linux}"; exit; }; echo fixture-kernel')
        self.script('id', 'echo 1000')
        self.script('pgrep', 'exit 1')
        self.script('pacman', '[[ "$1" != -Qu ]] || { printf "%s" "${UPDATES:-}"; exit "${QUERY_FAIL:-0}"; }; exit 0')
        self.script('sudo', 'echo unexpected-sudo >> "$TRACE"; exit 99')
        self.script('omarchy', '''printf 'system:update\\n' >> "$TRACE"
[[ "$*" == update ]] || exit 99
if [[ "${MAKE_REBOOT:-0}" == 1 ]]; then
  mkdir -p "$SETUPDOTS_USER_ROOT/.local/state/omarchy"
  touch "$SETUPDOTS_USER_ROOT/.local/state/omarchy/reboot-required"
fi
exit "${UPDATE_CODE:-0}"''')
        self.real_git = shutil.which('git')
        self.script('git', f'if [[ "$1" == clone ]]; then echo clone >> "$TRACE"; exit 44; fi\nexec "{self.real_git}" "$@"')
        for name in NAMES:
            repo = self.repos / name
            repo.mkdir(parents=True)
            subprocess.run([self.real_git, '-C', str(repo), 'init', '-q'], check=True)
            subprocess.run([self.real_git, '-C', str(repo), 'remote', 'add', 'origin', f'git@github.com:ChazBeaver/{name}.git'], check=True)
            for entry in ('install.sh', 'doctor.sh'):
                script = repo / entry
                script.write_text('''#!/usr/bin/env bash
set -euo pipefail
name="$(basename "$PWD")"
entry="$(basename "$0")"
phase=install
if [[ "${1:-}" == --list ]]; then
  printf 'default\\tfull\\n'
  for profile in ${LIST_PROFILES:-full lite core}; do printf 'profile\\t%s\\t\\n' "$profile"; done
  for group in ${LIST_GROUPS:-devops apps}; do printf 'group\\t%s\\t\\n' "$group"; done
  [[ "${LIST_GARBAGE:-0}" != 1 ]] || printf 'profile\\t\\377\\376\\n'
  [[ "${LIST_HANG:-0}" != 1 ]] || sleep 30
  exit "${LIST_EXIT:-0}"
fi
[[ "$entry" != doctor.sh ]] || phase=doctor
[[ "${1:-}" != --check ]] || phase=preflight
attended=false
if [[ "$entry" == install.sh && "$phase" == install && "${1:-}" != --non-interactive ]]; then attended=true; fi
if [[ "$attended" == true ]]; then
  [[ "${EXPECT_ATTENDED:-0}" == 1 ]] || exit 93
  (exec 3</dev/tty) 2>/dev/null || exit 94   # the terminal must be reachable for sudo
else
  [[ ! -t 0 ]]
  if read -r answer; then exit 90; fi
  if (exec 3</dev/tty) 2>/dev/null; then exit 91; fi
  if [[ "$entry" == install.sh && "$phase" == install ]]; then
    [[ "$1" == --non-interactive && "$2" == --log-dir ]] || exit 92
  fi
fi
printf '%s:%s\\n' "$name" "$phase" >> "$TRACE"
printf '%s:%s:%s\\n' "$name" "$phase" "$*" >> "$TRACE.args"
printf 'stderr:%s:%s\\n' "$name" "$phase" >&2
[[ "${HOLD_STAGE:-}" != "$name:$phase" ]] || sleep 30
[[ "${FAIL_STAGE:-}" != "$name:$phase" ]] || exit 42
''')
                script.chmod(0o755)

    def script(self, name, text):
        path = self.bin / name
        path.write_text('#!/usr/bin/env bash\nset -euo pipefail\n' + text + '\n')
        path.chmod(0o755)

    def invoke(self, *args):
        return subprocess.run([str(ROOT / 'install.sh'), '--non-interactive', *args], env=self.env,
                              capture_output=True, text=True, timeout=10)

    def trace(self):
        path = self.root / 'trace'
        return path.read_text().splitlines() if path.exists() else []

    def arguments(self, name, phase):
        """Options the coordinator passed to one owner stage, without the log path."""
        path = self.root / 'trace.args'
        lines = [line for line in path.read_text().splitlines() if line.startswith(f'{name}:{phase}:')] if path.exists() else []
        self.assertTrue(lines, f'{name}:{phase} never ran')
        words = lines[-1].split(':', 2)[2].split(' ')
        if '--log-dir' in words:
            del words[words.index('--log-dir'):words.index('--log-dir') + 2]
        return [word for word in words if word]

    def result(self):
        paths = sorted((self.root / 'state/setupdots/runs').glob('*/result.json'), key=lambda p:p.stat().st_mtime_ns)
        return json.loads(paths[-1].read_text())

    def test_linux_defaults_order_and_rerun(self):
        for _ in range(2):
            proc = self.invoke('--system-ready')
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        trace = self.trace()
        installs = [line for line in trace if line.endswith(':install')]
        self.assertEqual(installs, [f'{n}:install' for n in NAMES] * 2)
        self.assertLess(trace.index('omarchy-theme-vault:preflight'), trace.index('appdots:install'))
        self.assertNotIn('system:update', trace)
        self.assertEqual(self.result()['exit_code'], 0)
        for path in (self.root / 'state/setupdots/runs').glob('*/output.log'):
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertIn('stderr:hyprdots:install', path.read_text())

    def test_linux_defaults_clone_all_missing_components(self):
        seeds = self.root / 'seeds'
        self.repos.rename(seeds)
        self.env['SD_SEED_REPOS'] = str(seeds)
        self.script('git', f'''if [[ "$1" == clone ]]; then
  [[ "$2" == -- ]]
  name="${{3##*/}}"; name="${{name%.git}}"
  printf '%s:clone\\n' "$name" >> "$TRACE"
  cp -a "$SD_SEED_REPOS/$name" "$4"
  exit 0
fi
exec "{self.real_git}" "$@"''')
        proc = self.invoke('--system-ready')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        trace = self.trace()
        self.assertEqual([x for x in trace if x.endswith(':clone')], [n + ':clone' for n in NAMES])
        self.assertLess(trace.index('omarchy-theme-vault:clone'), trace.index('appdots:preflight'))
        self.assertEqual([x for x in trace if x.endswith(':install')], [n + ':install' for n in NAMES])

    def test_explicit_selection_overrides_defaults_and_doctor_uses_saved_selection(self):
        for name in ('agentdots', 'omarchy-theme-vault'):
            shutil.rmtree(self.repos / name)
        proc = self.invoke('--system-ready', '--select', 'hyprdots')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], ['appdots:install', 'hyprdots:install'])
        self.assertFalse(any(x.split(':')[0] in ['wikinotes'] + NAMES[3:] for x in self.trace()))
        self.assertNotIn('clone', self.trace())
        doctor = subprocess.run([str(ROOT / 'doctor.sh')], env=self.env, capture_output=True, text=True, timeout=10)
        self.assertEqual(doctor.returncode, 0, doctor.stdout + doctor.stderr)

    def test_explicit_required_only_selection(self):
        for name in NAMES[2:]:
            shutil.rmtree(self.repos / name)
        proc = self.invoke('--system-ready', '--select', 'appdots,wikinotes')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], [n + ':install' for n in NAMES[:2]])
        self.assertNotIn('clone', self.trace())

    def test_wikinotes_can_be_omitted(self):
        for name in NAMES[1:]:
            shutil.rmtree(self.repos / name)
        proc = self.invoke('--system-ready', '--select', 'appdots')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], ['appdots:install'])
        doctor = subprocess.run([str(ROOT / 'doctor.sh')], env=self.env, capture_output=True, text=True, timeout=10)
        self.assertEqual(doctor.returncode, 0, doctor.stdout + doctor.stderr)

    def test_default_build_passes_profiles_and_addons_to_owners(self):
        proc = self.invoke('--system-ready')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual(self.arguments('appdots', 'preflight'), ['--check', '--profile', 'full', '--with', 'devops'])
        self.assertEqual(self.arguments('appdots', 'install'), ['--non-interactive', '--profile', 'full', '--with', 'devops'])
        self.assertEqual(self.arguments('hyprdots', 'install'), ['--non-interactive', '--profile', 'full'])
        self.assertEqual(self.arguments('wikinotes', 'install'), ['--non-interactive', '--profile', 'full'])
        self.assertEqual(self.arguments('agentdots', 'install'), ['--non-interactive', '--profile', 'full'])
        self.assertEqual(self.arguments('agentdots', 'preflight'), ['--check', '--profile', 'full'])
        stages = {record['stage']: record['status'] for record in self.result()['stages']}
        self.assertEqual(stages['build'], 'omarchy-full')
        self.assertEqual(stages['appdots:options'], 'full with devops')

    def test_named_build_selects_repositories_and_profile(self):
        for name in NAMES[2:]:
            shutil.rmtree(self.repos / name)
        proc = self.invoke('--system-ready', '--build', 'homelab-devops')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], ['appdots:install', 'wikinotes:install'])
        self.assertEqual(self.arguments('appdots', 'install'), ['--non-interactive', '--profile', 'lite', '--with', 'devops'])
        self.assertEqual(self.arguments('wikinotes', 'install'), ['--non-interactive', '--profile', 'full'])
        self.assertNotIn('clone', self.trace())

    def test_selection_outside_the_build_uses_owner_defaults(self):
        for name in ('wikinotes', 'agentdots', 'omarchy-theme-vault'):
            shutil.rmtree(self.repos / name)
        proc = self.invoke('--system-ready', '--build', 'homelab-lite', '--select', 'hyprdots')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], ['appdots:install', 'hyprdots:install'])
        self.assertEqual(self.arguments('appdots', 'install'), ['--non-interactive', '--profile', 'lite'])
        self.assertEqual(self.arguments('hyprdots', 'install'), ['--non-interactive'])

    def test_profile_or_group_the_owner_does_not_offer_stops_before_preflight(self):
        for variable, value in [('LIST_PROFILES', 'lite'), ('LIST_GROUPS', 'apps'), ('LIST_EXIT', '5')]:
            with self.subTest(variable=variable):
                self.env[variable] = value
                proc = self.invoke('--system-ready')
                self.assertEqual(proc.returncode, 2, proc.stdout + proc.stderr)
                self.assertEqual(self.trace(), [])
                self.assertEqual(self.result()['exit_code'], 2)
                del self.env[variable]

    def test_owner_list_that_hangs_or_prints_garbage_is_an_options_failure(self):
        self.env['SETUPDOTS_LIST_TIMEOUT'] = '1'
        for variable in ('LIST_HANG', 'LIST_GARBAGE'):
            with self.subTest(variable=variable):
                self.env[variable] = '1'
                self.env['LIST_PROFILES'] = 'lite' if variable == 'LIST_GARBAGE' else 'full lite core'
                proc = self.invoke('--system-ready')
                self.assertEqual(proc.returncode, 2, proc.stdout + proc.stderr)
                self.assertEqual(self.trace(), [])
                failed = [r['stage'] for r in self.result()['stages'] if r['exit_code']]
                self.assertEqual(failed, ['appdots:options'])
                del self.env[variable]

    def test_build_cannot_give_a_profile_to_an_entry_point_without_options(self):
        preview = self.root / 'preview'
        (preview / 'config').mkdir(parents=True)
        shutil.copy2(ROOT / 'plan.sh', preview / 'plan.sh')
        shutil.copy2(ROOT / 'config/repositories.tsv', preview / 'config/repositories.tsv')
        # An entry point other than ./install.sh cannot be given a profile.
        manifest = (ROOT / 'config/repositories.tsv').read_text().replace('agentdots.git\tlinux\tdefault\t./install.sh', 'agentdots.git\tlinux\tdefault\t./sync.sh')
        self.assertIn('./sync.sh', manifest)
        (preview / 'config/repositories.tsv').write_text(manifest)
        builds = (ROOT / 'config/builds.tsv').read_text()
        self.assertIn('agentdots\tfull\t-', builds)
        for text in (builds, (ROOT / 'config/builds.tsv').read_text().rstrip('\n') + '\nmixed\tany\tappdots\tlite\t-\nmixed\tmacos\twikinotes\tfull\t-',
                     (ROOT / 'config/builds.tsv').read_text() + 'last\tany\tappdots\tBad;profile\t-'):
            with self.subTest(text=text[-40:]):
                (preview / 'config/builds.tsv').write_text(text)
                plan = subprocess.run([str(preview / 'plan.sh'), '--non-interactive'], env=self.env,
                                      capture_output=True, text=True, timeout=10)
                self.assertEqual(plan.returncode, 1, plan.stdout + plan.stderr)

    def test_bare_build_name_and_list(self):
        for name in NAMES[2:]:
            shutil.rmtree(self.repos / name)
        proc = subprocess.run([str(ROOT / 'install.sh'), 'homelab-lite', '--system-ready'], env=self.env,
                              capture_output=True, text=True, timeout=10)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual(self.arguments('appdots', 'install'), ['--non-interactive', '--profile', 'lite'])
        listing = subprocess.run([str(ROOT / 'install.sh'), 'list'], env=self.env, capture_output=True, text=True, timeout=10)
        self.assertEqual(listing.returncode, 0)
        for build in ('omarchy-full', 'macos-full', 'homelab-lite', 'homelab-devops'):
            self.assertIn(build, listing.stdout)
        # The list is a short table: this machine, its usual build, and the command.
        self.assertIn('This machine: Omarchy Linux', listing.stdout)
        self.assertRegex(listing.stdout, r'omarchy-full \* +everything')
        self.assertIn('./install.sh BUILD --system-ready', listing.stdout)
        self.assertIn('not for this machine: macos-full', listing.stdout)
        self.assertLessEqual(max(len(line) for line in listing.stdout.splitlines()), 72)
        self.env['PLATFORM'] = 'Darwin'
        mac = subprocess.run([str(ROOT / 'install.sh'), 'list'], env=self.env, capture_output=True, text=True, timeout=10)
        self.assertIn('This machine: macOS', mac.stdout)
        self.assertRegex(mac.stdout, r'macos-full \* ')
        self.assertIn('Install:  ./install.sh BUILD\n', mac.stdout)
        self.assertIn('not for this machine: omarchy-full', mac.stdout)
        del self.env['PLATFORM']
        # Every build has a plain-language description.
        described = {line.split('\t')[0] for line in (ROOT / 'config/build-descriptions.tsv').read_text().splitlines()
                     if line and not line.startswith('#')}
        builds = {line.split('\t')[0] for line in (ROOT / 'config/builds.tsv').read_text().splitlines()
                  if line and not line.startswith('#')}
        self.assertEqual(described, builds)
        two = subprocess.run([str(ROOT / 'install.sh'), 'homelab-lite', 'extra'], env=self.env, capture_output=True, text=True, timeout=10)
        self.assertEqual(two.returncode, 2)

    def test_unknown_or_wrong_platform_build_fails_before_state(self):
        for build in ('nope', 'macos-full', 'Bad;name'):
            with self.subTest(build=build):
                self.assertEqual(self.invoke('--system-ready', '--build', build).returncode, 2)
                self.assertFalse((self.root / 'state').exists())
                self.assertEqual(self.trace(), [])

    def test_builds_hold_names_only_and_full_builds_match_the_manifest(self):
        manifest = [line.split('\t') for line in (ROOT / 'config/repositories.tsv').read_text().splitlines()
                    if line and not line.startswith('#')]
        builds = [line.split('\t') for line in (ROOT / 'config/builds.tsv').read_text().splitlines()
                  if line and not line.startswith('#')]
        for row in builds:
            self.assertEqual(len(row), 5, row)
            self.assertIn(row[2], [entry[0] for entry in manifest])
        for build, platforms in (('omarchy-full', ('all', 'linux')), ('macos-full', ('all',))):
            expected = [row[0] for row in manifest if row[2] in platforms and row[3] in ('required', 'default')]
            self.assertEqual([row[2] for row in builds if row[0] == build], expected)

    def test_empty_or_unknown_selection_fails_before_state(self):
        for choice in ('', 'unknown'):
            with self.subTest(choice=choice):
                self.assertNotEqual(self.invoke('--system-ready', '--select', choice).returncode, 0)
                self.assertFalse((self.root / 'state').exists())
                self.assertEqual(self.trace(), [])

    def test_optional_components_are_not_automatically_selected(self):
        preview = self.root / 'preview'
        (preview / 'config').mkdir(parents=True)
        shutil.copy2(ROOT / 'plan.sh', preview / 'plan.sh')
        shutil.copy2(ROOT / 'config/builds.tsv', preview / 'config/builds.tsv')
        manifest = (ROOT / 'config/repositories.tsv').read_text()
        manifest += 'extra\tgit@github.com:example/extra.git\tlinux\toptional\t./install.sh\t./doctor.sh\n'
        (preview / 'config/repositories.tsv').write_text(manifest)
        plan = subprocess.run([str(preview / 'plan.sh'), '--non-interactive'], env=self.env,
                              capture_output=True, text=True, timeout=10)
        self.assertEqual(plan.returncode, 0, plan.stdout + plan.stderr)
        self.assertRegex(plan.stdout, r'extra\s+not selected')
        for name in NAMES:
            self.assertRegex(plan.stdout, rf'{name}\s+selected')

    def test_missing_acknowledgement_cannot_install(self):
        self.assertEqual(self.invoke().returncode, 4)
        self.assertEqual(self.trace(), [])

    def test_pending_updates_and_database_errors_block(self):
        for variable, value in [('UPDATES', 'pkg 1 -> 2'), ('QUERY_FAIL', '2')]:
            self.env[variable] = value
            self.assertEqual(self.invoke('--system-ready').returncode, 4)
            self.assertEqual(self.trace(), [])
            del self.env[variable]

    def test_reboot_and_package_lock(self):
        marker = self.root / 'user/.local/state/omarchy/reboot-required'
        marker.parent.mkdir(parents=True)
        marker.touch()
        self.assertEqual(self.invoke('--system-ready').returncode, 3)
        marker.unlink()
        lock = self.system / 'var/lib/pacman/db.lck'
        lock.parent.mkdir(parents=True)
        lock.touch()
        self.assertEqual(self.invoke('--system-ready').returncode, 4)
        self.assertEqual(self.trace(), [])

    def test_kernel_reboot_then_rerun(self):
        kernel = self.system / 'usr/lib/modules/new-kernel/vmlinuz'
        kernel.parent.mkdir(parents=True)
        kernel.touch()
        self.assertEqual(self.invoke('--system-ready').returncode, 3)
        kernel.parent.rename(kernel.parent.with_name('fixture-kernel'))
        self.assertEqual(self.invoke('--system-ready').returncode, 0)

    def test_preflight_prevents_all_owner_installations(self):
        self.env['FAIL_STAGE'] = 'wikinotes:preflight'
        self.assertEqual(self.invoke('--system-ready').returncode, 42)
        self.assertFalse(any(x.endswith(':install') for x in self.trace()))

    def test_failed_app_blocks_hypr_but_runs_independent_components(self):
        self.env['FAIL_STAGE'] = 'appdots:install'
        self.assertEqual(self.invoke('--system-ready').returncode, 42)
        self.assertNotIn('hyprdots:install', self.trace())
        for name in ('wikinotes', 'agentdots', 'omarchy-theme-vault'):
            self.assertIn(name + ':install', self.trace())
        self.assertEqual(self.result()['exit_code'], 42)
        self.assertFalse((self.root / 'registry').exists())

    def test_doctor_failure_is_incomplete(self):
        self.env['FAIL_STAGE'] = 'wikinotes:doctor'
        self.assertEqual(self.invoke('--system-ready').returncode, 42)
        self.assertEqual(self.result()['exit_code'], 42)

    def test_macos_filters_before_clone_or_execution(self):
        self.env['PLATFORM'] = 'Darwin'
        for name in NAMES[2:]:
            shutil.rmtree(self.repos / name)
        self.assertEqual(self.invoke().returncode, 0)
        self.assertFalse(any(x.split(':')[0] in NAMES[2:] for x in self.trace()))
        self.assertNotIn('clone', self.trace())
        self.assertNotIn('system:update', self.trace())
        self.assertNotEqual(self.invoke('--select', 'hyprdots').returncode, 0)

    def test_unknown_platform_fails_before_state(self):
        self.env['PLATFORM'] = 'FreeBSD'
        self.assertNotEqual(self.invoke().returncode, 0)
        self.assertFalse((self.root / 'state').exists())

    def test_other_linux_installs_the_lite_build_without_omarchy_stages(self):
        (self.system / 'usr/share/omarchy/default/hypr/bootstrap.lua').unlink()
        for name in NAMES[2:]:
            shutil.rmtree(self.repos / name)
        proc = self.invoke()  # no OS-preparation acknowledgement is needed off Omarchy
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], ['appdots:install', 'wikinotes:install'])
        self.assertEqual(self.arguments('appdots', 'install'), ['--non-interactive', '--profile', 'lite'])
        self.assertNotIn('clone', self.trace())
        self.assertNotIn('system:update', self.trace())
        stages = {record['stage']: record['status'] for record in self.result()['stages']}
        self.assertEqual(stages['build'], 'homelab-lite')
        self.assertEqual(stages['system'], 'platform skip')
        self.assertEqual(stages['hyprdots'], 'platform skip')

    def test_other_linux_rejects_omarchy_components_before_state(self):
        (self.system / 'usr/share/omarchy/default/hypr/bootstrap.lua').unlink()
        for arguments in (('--select', 'hyprdots'), ('--build', 'omarchy-full'), ('--select', 'appdots', '--initialize')):
            with self.subTest(arguments=arguments):
                self.assertNotEqual(self.invoke(*arguments).returncode, 0)
                self.assertFalse((self.root / 'state').exists())
                self.assertEqual(self.trace(), [])

    def test_other_linux_can_leave_wikinotes_out(self):
        (self.system / 'usr/share/omarchy/default/hypr/bootstrap.lua').unlink()
        for name in NAMES[1:]:
            shutil.rmtree(self.repos / name)
        proc = self.invoke('--select', 'appdots')
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], ['appdots:install'])

    def test_origin_and_missing_script_rejected_before_installation(self):
        subprocess.run([self.real_git, '-C', str(self.repos / 'appdots'), 'remote', 'set-url', 'origin', 'git@github.com:other/appdots.git'], check=True)
        self.assertNotEqual(self.invoke('--system-ready').returncode, 0)
        self.assertEqual(self.trace(), [])

    def test_clone_failure_stops_run(self):
        shutil.rmtree(self.repos / 'appdots')
        self.assertEqual(self.invoke('--system-ready').returncode, 44)
        self.assertEqual(self.trace(), ['clone'])

    def test_lock_prevents_concurrent_run(self):
        state = self.root / 'state/setupdots'
        state.mkdir(parents=True)
        with (state / 'install.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertEqual(self.invoke('--system-ready').returncode, 75)
        self.assertEqual(self.trace(), [])

    def test_interrupt_records_failure_and_releases_lock(self):
        self.env['HOLD_STAGE'] = 'appdots:install'
        proc = subprocess.Popen([str(ROOT / 'install.sh'), '--non-interactive', '--system-ready'], env=self.env,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            deadline = time.monotonic() + 5
            while 'appdots:install' not in self.trace():
                if time.monotonic() > deadline:
                    self.fail('installer never reached owner')
                time.sleep(.02)
            proc.terminate()
            stdout, stderr = proc.communicate(timeout=8)
            self.assertEqual(proc.returncode, 143, stdout + stderr)
            self.assertEqual(self.result()['exit_code'], 143)
        finally:
            if proc.poll() is None:
                proc.kill(); proc.communicate()
        del self.env['HOLD_STAGE']
        self.assertEqual(self.invoke('--system-ready').returncode, 0)

    def prepare(self):
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(str(ROOT / 'prepare-system.sh'), [str(ROOT / 'prepare-system.sh')], self.env)
        try:
            deadline = time.monotonic() + 8
            while time.monotonic() < deadline:
                if select.select([fd], [], [], .1)[0]:
                    try:
                        if not os.read(fd, 65536): break
                    except OSError:
                        break
            else:
                os.kill(pid, signal.SIGKILL)
                self.fail('preparation hung')
        finally:
            os.close(fd)
            _, status = os.waitpid(pid, 0)
        return os.waitstatus_to_exitcode(status)

    def test_supported_update_failure_and_reboot_checkpoint(self):
        self.env['UPDATE_CODE'] = '42'
        self.assertEqual(self.prepare(), 42)
        self.assertEqual(self.trace(), ['system:update'])
        self.assertEqual(self.result()['exit_code'], 42)
        self.env['UPDATE_CODE'] = '0'
        self.env['MAKE_REBOOT'] = '1'
        self.assertEqual(self.prepare(), 3)
        marker = self.root / 'user/.local/state/omarchy/reboot-required'
        marker.unlink()
        self.assertEqual(self.invoke('--system-ready').returncode, 0)

    def terminal(self, arguments, answers=b''):
        """Run the installer at a pseudo-terminal: an attended run with one sudo request."""
        self.env['EXPECT_ATTENDED'] = '1'
        self.script('sudo', 'printf "sudo %s\\n" "$*" >> "$TRACE.sudo"\n[[ "$1" == -v ]]')
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(str(ROOT / 'install.sh'), [str(ROOT / 'install.sh'), *arguments], self.env)
        os.write(fd, answers)
        try:
            deadline = time.monotonic() + 8
            while time.monotonic() < deadline:
                if select.select([fd], [], [], .1)[0]:
                    try:
                        if not os.read(fd, 65536): break
                    except OSError:
                        break
            else:
                os.kill(pid, signal.SIGKILL)
                self.fail('attended installer hung')
        finally:
            os.close(fd)
            _, status = os.waitpid(pid, 0)
        return os.waitstatus_to_exitcode(status)

    def test_bare_build_at_a_terminal_is_attended_and_asks_for_sudo_once(self):
        self.assertEqual(self.terminal(['omarchy-full', '--system-ready']), 0)
        installs = [line for line in self.trace() if line.endswith(':install')]
        self.assertEqual(installs, [f'{n}:install' for n in NAMES])
        self.assertFalse(any(line.endswith(':preflight') for line in self.trace()))
        # Owners receive the words a person would type, in this terminal.
        self.assertEqual(self.arguments('appdots', 'install'), ['full', 'add', 'devops'])
        self.assertEqual(self.arguments('agentdots', 'install'), ['full'])
        sudo = (self.root / 'trace.sudo').read_text().splitlines()
        self.assertEqual(sudo.count('sudo -v'), 1, sudo)
        stages = {record['stage']: record['status'] for record in self.result()['stages']}
        self.assertEqual(stages['mode'], 'attended')
        self.assertEqual(self.result()['exit_code'], 0)

    def test_non_interactive_at_a_terminal_stays_unattended(self):
        self.script('sudo', 'printf "sudo %s\\n" "$*" >> "$TRACE.sudo"; exit 99')
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(str(ROOT / 'install.sh'), [str(ROOT / 'install.sh'), 'omarchy-full', '--non-interactive', '--system-ready'], self.env)
        try:
            while True:
                try:
                    if not os.read(fd, 65536): break
                except OSError:
                    break
        finally:
            os.close(fd)
            _, status = os.waitpid(pid, 0)
        self.assertEqual(os.waitstatus_to_exitcode(status), 0)
        self.assertEqual(self.arguments('appdots', 'install'), ['--non-interactive', '--profile', 'full', '--with', 'devops'])
        self.assertFalse((self.root / 'trace.sudo').exists())

    def guided(self, answers):
        self.env['EXPECT_ATTENDED'] = '1'
        self.script('sudo', 'printf "sudo %s\\n" "$*" >> "$TRACE.sudo"\n[[ "$1" == -v ]]')
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(str(ROOT / 'install.sh'), [str(ROOT / 'install.sh'), '--guided', '--system-ready'], self.env)
        os.write(fd, answers)
        try:
            deadline = time.monotonic() + 8
            while time.monotonic() < deadline:
                if select.select([fd], [], [], .1)[0]:
                    try:
                        if not os.read(fd, 65536): break
                    except OSError:
                        break
            else:
                os.kill(pid, signal.SIGKILL)
                self.fail('guided selector hung')
        finally:
            os.close(fd)
            _, status = os.waitpid(pid, 0)
        self.assertEqual(os.waitstatus_to_exitcode(status), 0)

    def test_guided_linux_selection_matches_noninteractive(self):
        self.guided(b'y\ny\ny\ny\n')  # Wikinotes, Hyprdots, Agentdots, theme vault
        guided_trace = [line for line in self.trace() if not line.endswith(':preflight')]
        (self.root / 'trace').unlink()
        self.assertEqual(self.invoke('--system-ready').returncode, 0)
        self.assertEqual([line for line in self.trace() if not line.endswith(':preflight')], guided_trace)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], [n + ':install' for n in NAMES])

    def test_guided_linux_can_decline_defaults(self):
        for name in NAMES[2:]:
            shutil.rmtree(self.repos / name)
        self.guided(b'y\nn\nn\nn\n')  # keep Wikinotes, decline the Omarchy-only repositories
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], [n + ':install' for n in NAMES[:2]])
        self.assertNotIn('clone', self.trace())

    def test_guided_linux_can_decline_everything_optional(self):
        for name in NAMES[1:]:
            shutil.rmtree(self.repos / name)
        self.guided(b'n\nn\nn\nn\n')
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], ['appdots:install'])
        self.assertEqual(self.arguments('appdots', 'install'), ['full', 'add', 'devops'])

    def test_initial_preferences_blocked_after_owner_failure(self):
        self.env['FAIL_STAGE'] = 'hyprdots:install'
        self.assertEqual(self.invoke('--system-ready', '--select', 'hyprdots', '--initialize').returncode, 42)
        self.assertTrue(any(r['stage'] == 'initial-preferences' and r['status'].startswith('blocked') for r in self.result()['stages']))
        self.assertNotIn('system:update', self.trace())

    def test_os_preparation_requires_terminal(self):
        result = subprocess.run([str(ROOT / 'prepare-system.sh')], env=self.env, stdin=subprocess.DEVNULL, capture_output=True)
        self.assertEqual(result.returncode, 4)
        self.assertEqual(self.trace(), [])


if __name__ == '__main__':
    unittest.main()
