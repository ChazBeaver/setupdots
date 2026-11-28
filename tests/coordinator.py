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
        for key in ('FAIL_STAGE', 'HOLD_STAGE', 'QUERY_FAIL', 'UPDATES', 'PLATFORM', 'UPDATE_CODE', 'MAKE_REBOOT'):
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
            for entry in ('install.sh', 'sync.sh', 'doctor.sh'):
                script = repo / entry
                script.write_text('''#!/usr/bin/env bash
set -euo pipefail
name="$(basename "$PWD")"
entry="$(basename "$0")"
phase=install
[[ "$entry" != doctor.sh ]] || phase=doctor
[[ "${1:-}" != --check ]] || phase=preflight
[[ ! -t 0 ]]
if read -r answer; then exit 90; fi
if (exec 3</dev/tty) 2>/dev/null; then exit 91; fi
if [[ "$entry" == install.sh && "$phase" == install ]]; then
  [[ "$1" == --non-interactive && "$2" == --log-dir ]] || exit 92
fi
printf '%s:%s\\n' "$name" "$phase" >> "$TRACE"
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
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], [n + ':install' for n in NAMES[:3]])
        self.assertFalse(any(x.split(':')[0] in NAMES[3:] for x in self.trace()))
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

    def test_linux_without_omarchy_fails_before_state(self):
        (self.system / 'usr/share/omarchy/default/hypr/bootstrap.lua').unlink()
        self.assertNotEqual(self.invoke('--system-ready').returncode, 0)
        self.assertFalse((self.root / 'state').exists())
        self.assertEqual(self.trace(), [])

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

    def guided(self, answers):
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
        self.guided(b'y\ny\ny\n')
        guided_trace = self.trace()
        (self.root / 'trace').unlink()
        self.assertEqual(self.invoke('--system-ready').returncode, 0)
        self.assertEqual(self.trace(), guided_trace)
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], [n + ':install' for n in NAMES])

    def test_guided_linux_can_decline_defaults(self):
        for name in NAMES[2:]:
            shutil.rmtree(self.repos / name)
        self.guided(b'n\nn\nn\n')
        self.assertEqual([x for x in self.trace() if x.endswith(':install')], [n + ':install' for n in NAMES[:2]])
        self.assertNotIn('clone', self.trace())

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
