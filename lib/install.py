"""Coordinate validated owner commands; configuration remains in the owners."""
import csv
import os
from pathlib import Path
import shutil
import subprocess
import sys
from run import supervised

ROOT = Path(__file__).resolve().parents[1]
STATE = Path(os.environ.get('XDG_STATE_HOME', str(Path.home() / '.local/state'))) / 'setupdots'
REPOS = Path(os.environ.get('SETUPDOTS_REPOSITORY_ROOT', str(Path.home() / 'Projects/home'))).absolute()
REGISTRY = os.environ.get('SETUPDOTS_REGISTRY_FILE', str(Path.home() / '.dotfiles-env.sh'))


def install(run, platform, initialize, system_ready, selected):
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
            run.record(row[0], 'platform skip' if platform == 'macos' and row[2] == 'linux' else 'not selected')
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
    failure = 0
    for name, _, _, _, entry, _ in chosen:
        if name == 'agentdots':
            continue  # Its documented sync has no check-only mode; doctor runs afterward.
        code = run.command(f'{name}:preflight', [str(REPOS / name / entry), '--check'], cwd=REPOS / name)
        failure = failure or code
    if failure:
        return failure
    passed = set()
    for name, _, _, _, entry, doctor in chosen:
        if name == 'hyprdots' and 'appdots' not in passed:
            run.record(name, 'blocked by appdots', 1)
            failure = failure or 1
            continue
        command = [str(REPOS / name / entry)]
        if name != 'agentdots':
            command += ['--non-interactive', '--log-dir', str(run.directory / 'owners' / name)]
        code = run.command(f'{name}:install', command, cwd=REPOS / name)
        if code == 0:
            if doctor == '-':
                code = run.command(f'{name}:registration', ['bash', str(ROOT / 'lib/stage.sh'), 'registration', name, str(REPOS / name), REGISTRY])
            else:
                code = run.command(f'{name}:doctor', [str(REPOS / name / doctor)], cwd=REPOS / name)
        if code:
            failure = failure or code
        else:
            passed.add(name)
    if initialize:
        if failure or 'hyprdots' not in passed:
            run.record('initial-preferences', 'blocked by failed components', 1)
            failure = failure or 1
        else:
            code = run.command('initial-preferences', [str(ROOT / 'initial-preferences.sh'), str(REPOS / 'hyprdots'), str(STATE)])
            failure = failure or code
    if failure:
        return failure
    code = run.command('setupdots:register', ['bash', str(ROOT / 'lib/stage.sh'), 'register', REGISTRY])
    if code:
        return code
    return run.command('final:doctor', [str(ROOT / 'doctor.sh')])


if __name__ == '__main__':
    platform, initialize, ready, names = sys.argv[1:]
    sys.exit(supervised(STATE, lambda run: install(run, platform, initialize == 'true', ready == 'true', names.splitlines())))
