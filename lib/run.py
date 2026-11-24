"""Private run records and process supervision for Setupdots."""
import fcntl
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile


def stop(signum, frame):
    raise InterruptedError('interrupted')


class Run:
    def __init__(self, state):
        os.umask(0o077)
        state.mkdir(parents=True, exist_ok=True)
        self.lock = (state / 'install.lock').open('a')
        fcntl.flock(self.lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        parent = state / 'runs'
        parent.mkdir(exist_ok=True)
        self.directory = Path(tempfile.mkdtemp(prefix='run-', dir=parent))
        self.log = (self.directory / 'output.log').open('wb')
        self.records = []
        self.result = 1
        self.current = 'startup'
        print(f'Run log: {self.directory / "output.log"}', flush=True)

    def record(self, stage, status, code=None):
        self.records.append(dict(stage=stage, status=status, exit_code=code))
        message = f'{stage}: {status}' + (f' (exit {code})' if code is not None else '')
        print(message, flush=True)
        self.log.write((message + '\n').encode())
        self.log.flush()

    def command(self, stage, args, cwd=None, interactive=False):
        self.current = stage
        self.record(stage, 'running')
        child = subprocess.Popen(args, cwd=cwd, stdin=None if interactive else subprocess.DEVNULL,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 start_new_session=not interactive)
        try:
            while block := child.stdout.read1(65536):
                self.log.write(block)
                self.log.flush()
                try:
                    sys.stdout.buffer.write(block)
                    sys.stdout.buffer.flush()
                except BrokenPipeError:
                    pass
            code = child.wait()
            code = code if code >= 0 else 128 - code
        except BaseException:
            try:
                if interactive:
                    child.terminate()
                else:
                    os.killpg(child.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
            try:
                child.wait(timeout=5)
            except subprocess.TimeoutExpired:
                if interactive:
                    child.kill()
                else:
                    os.killpg(child.pid, signal.SIGKILL)
                child.wait()
            raise
        finally:
            child.stdout.close()
        self.record(stage, 'passed' if code == 0 else 'failed', code)
        return code

    def finish(self):
        self.log.close()
        (self.directory / 'result.json').write_text(json.dumps(
            dict(exit_code=self.result, stages=self.records), indent=2) + '\n')
        self.lock.close()
        print(f'Installation {"complete" if self.result == 0 else "incomplete"}: {self.directory / "result.json"}')


def supervised(state, operation):
    signal.signal(signal.SIGTERM, stop)
    run = None
    try:
        run = Run(state)
        run.result = operation(run)
    except BlockingIOError:
        print('Another Setupdots run is active.', file=sys.stderr)
        return 75
    except KeyboardInterrupt:
        if run:
            run.result = 130
            run.record(run.current, 'interrupted', 130)
        return 130
    except InterruptedError:
        if run:
            run.result = 143
            run.record(run.current, 'interrupted', 143)
        return 143
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f'Setupdots failed: {error}', file=sys.stderr)
        if run:
            run.result = 1
            run.record(run.current, 'failed', 1)
        return 1
    finally:
        if run:
            run.finish()
    return run.result
