"""Run the supported interactive updater without replacing any of its steps."""
import os
from pathlib import Path
import sys
from run import supervised

ROOT = Path(__file__).resolve().parents[1]
STATE = Path(os.environ.get('XDG_STATE_HOME', str(Path.home() / '.local/state'))) / 'setupdots'


def prepare(run):
    code = run.command('system:update', ['omarchy', 'update'], interactive=True)
    if code:
        return code
    code = run.command('system:check', ['bash', str(ROOT / 'lib/system-ready.sh')])
    if code == 0:
        print('OS preparation completed. Run install.sh with --system-ready to install repositories.')
    return code


sys.exit(supervised(STATE, prepare))
