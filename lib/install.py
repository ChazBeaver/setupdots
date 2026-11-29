"""Coordinate validated owner commands; configuration remains in the owners."""
import csv
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import threading
from run import supervised

ROOT = Path(__file__).resolve().parents[1]
STATE = Path(os.environ.get('XDG_STATE_HOME', str(Path.home() / '.local/state'))) / 'setupdots'
REPOS = Path(os.environ.get('SETUPDOTS_REPOSITORY_ROOT', str(Path.home() / 'Projects/home'))).absolute()
REGISTRY = os.environ.get('SETUPDOTS_REGISTRY_FILE', str(Path.home() / '.dotfiles-env.sh'))


def owner_options(profile, addons):
    """Options a build passes to an owner installer; none when it names no profile."""
    if profile == '-':
        return []
    return ['--profile', profile] + ([] if addons == '-' else ['--with', addons])


def offered(repo, entry):
    """Profiles and groups an owner publishes through its read-only --list."""
    child = subprocess.Popen([str(repo / entry), '--list'], cwd=repo, stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True)
    try:
        output, _ = child.communicate(timeout=float(os.environ.get('SETUPDOTS_LIST_TIMEOUT', '60')))
    except subprocess.TimeoutExpired:
        # Stop the whole process group so a hung owner leaves nothing behind.
        try:
            os.killpg(child.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        child.communicate()
        return None, None
    if child.returncode:
        return None, None
    rows = [line.split('\t') for line in output.decode('utf-8', 'replace').splitlines()]
    return ({row[1] for row in rows if len(row) > 1 and row[0] == 'profile'},
            {row[1] for row in rows if len(row) > 1 and row[0] == 'group'})


def sudo_once(run):
    """Ask for the sudo password once and keep it alive for the attended run."""
    if not shutil.which('sudo'):
        return
    quiet = dict(stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if subprocess.run(['sudo', '-n', 'true'], **quiet).returncode:
        print('Installing needs administrator rights. You will be asked for your password once.', flush=True)
        if subprocess.run(['sudo', '-v']).returncode:
            run.record('sudo', 'not authorized; steps that need it will ask or fail')
            return
    run.record('sudo', 'authorized for this run')

    def refresh():
        while not finished.wait(50):
            if subprocess.run(['sudo', '-n', '-v'], **quiet).returncode:
                return
    finished = threading.Event()
    threading.Thread(target=refresh, daemon=True).start()
    return finished


def attended_words(profile, addons):
    """The same request in the words a person types: ./install.sh lite add devops."""
    if profile == '-':
        return ['reinstall']
    return [profile] + ([] if addons == '-' else ['add'] + addons.split(','))


def install(run, platform, initialize, system_ready, build, requests, attended=False):
    selected = list(requests)
    run.record('build', build)
    run.record('mode', 'attended' if attended else 'unattended')
    for command in ('git', 'bash'):
        if not shutil.which(command):
            run.record('prerequisites', f'missing {command}', 4)
            return 4
    os.environ.update(GIT_TERMINAL_PROMPT='0', GCM_INTERACTIVE='Never', GIT_ASKPASS='/usr/bin/false',
                      SSH_ASKPASS='/usr/bin/false', SSH_ASKPASS_REQUIRE='never', SUDO_ASKPASS='/usr/bin/false',
                      GIT_SSH_COMMAND='ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=15',
                      NONINTERACTIVE='1', DOTFILES_REGISTRY_FILE=REGISTRY)
    rows = [row for row in csv.reader((ROOT / 'config/repositories.tsv').read_text().splitlines(), delimiter='\t')
            if row and not row[0].startswith('#')]
    for row in rows:
        if row[0] not in selected:
            run.record(row[0], 'platform skip' if platform != 'linux' and row[2] == 'linux' else 'not selected')
    if platform == 'linux':
        if not system_ready:
            print('Complete ./prepare-system.sh in a terminal, reboot if requested, then rerun with --system-ready.', file=sys.stderr)
            run.record('system', 'preparation not acknowledged', 4)
            return 4
        code = run.command('system:check', ['bash', str(ROOT / 'lib/system-ready.sh')])
        if code:
            return code
    else:
        run.record('system', 'platform skip')
    chosen = [row for row in rows if row[0] in selected]
    REPOS.mkdir(parents=True, exist_ok=True)
    (STATE / 'last-selection').write_text(''.join(row[0] + '\n' for row in chosen))
    if initialize:
        (STATE / 'initial-preferences-requested').write_text('requested\n')
    # Acquire and validate all checkouts before installing any component.
    for name, source, _, _, entry, doctor in chosen:
        repo = REPOS / name
        if not repo.exists() and not repo.is_symlink():
            code = run.command(f'{name}:clone', ['git', 'clone', '--', source, str(repo)])
            if code:
                return code
        code = run.command(f'{name}:validate', ['bash', str(ROOT / 'lib/stage.sh'), 'validate', str(repo), source, entry, doctor])
        if code:
            return code
        revision = subprocess.run(['git', '-C', str(repo), 'rev-parse', '--verify', 'HEAD'], capture_output=True, text=True)
        run.record(f'{name}:revision', revision.stdout.strip() if revision.returncode == 0 else 'unborn checkout')
    # Every profile and add-on a build names must be one the owner offers.
    # Setupdots never stores what a profile contains.
    for name, _, _, _, entry, _ in chosen:
        profile, addons = requests[name]
        if profile == '-':
            continue
        run.current = f'{name}:options'
        run.record(f'{name}:options', profile + ('' if addons == '-' else f' with {addons}'))
        if entry != './install.sh':
            # Only install.sh understands --list; another entry point would run for real.
            run.record(f'{name}:options', 'this repository takes no profile; use "-" in the build', 2)
            return 2
        profiles, groups = offered(REPOS / name, entry)
        if profiles is None:
            run.record(f'{name}:options', 'the owner installer did not list its profiles', 2)
            return 2
        unknown = ([] if profile in profiles else [f'profile {profile}']) + \
            ([] if addons == '-' else [f'group {group}' for group in addons.split(',') if group not in groups])
        if unknown:
            run.record(f'{name}:options', 'not offered by the owner: ' + ', '.join(unknown), 2)
            return 2
    failure = 0
    for name, _, _, _, entry, _ in chosen:
        if attended:
            break  # The unattended pre-check would demand password-free sudo; someone is here to type it.
        code = run.command(f'{name}:preflight', [str(REPOS / name / entry), '--check'] + owner_options(*requests[name]),
                           cwd=REPOS / name)
        failure = failure or code
    if failure:
        return failure
    keepalive = sudo_once(run) if attended else None
    passed = set()
    for name, _, _, _, entry, doctor in chosen:
        if name == 'hyprdots' and 'appdots' not in passed:
            run.record(name, 'blocked by appdots', 1)
            failure = failure or 1
            continue
        # Every owner is installed the same way, through its own ./install.sh:
        # in this terminal when attended, detached and never prompting otherwise.
        if attended:
            command = [str(REPOS / name / entry)] + attended_words(*requests[name])
        else:
            command = [str(REPOS / name / entry), '--non-interactive', '--log-dir', str(run.directory / 'owners' / name)]
            command += owner_options(*requests[name])
        code = run.command(f'{name}:install', command, cwd=REPOS / name, interactive=attended)
        if code == 0:
            if doctor == '-':
                code = run.command(f'{name}:registration', ['bash', str(ROOT / 'lib/stage.sh'), 'registration', name, str(REPOS / name), REGISTRY])
            else:
                code = run.command(f'{name}:doctor', [str(REPOS / name / doctor)], cwd=REPOS / name)
        if code:
            failure = failure or code
        else:
            passed.add(name)
    if keepalive:
        keepalive.set()
    if initialize:
        if failure or 'hyprdots' not in passed:
            run.record('initial-preferences', 'blocked by failed components', 1)
            failure = failure or 1
        else:
            code = run.command('initial-preferences', [str(ROOT / 'scripts/initial-preferences.sh'), str(REPOS / 'hyprdots'), str(STATE)])
            failure = failure or code
    if failure:
        return failure
    code = run.command('setupdots:register', ['bash', str(ROOT / 'lib/stage.sh'), 'register', REGISTRY])
    if code:
        return code
    return run.command('final:doctor', [str(ROOT / 'doctor.sh')])


if __name__ == '__main__':
    platform, initialize, ready, build, selection, attended = sys.argv[1:]
    requests = {}
    for line in selection.splitlines():
        name, profile, addons = line.split('\t')
        requests[name] = (profile, addons)
    sys.exit(supervised(STATE, lambda run: install(run, platform, initialize == 'true', ready == 'true', build, requests, attended == 'true')))
