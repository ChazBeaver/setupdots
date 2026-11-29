"""Run a script at a pseudo-terminal and type answers into it.

Usage: terminal.py SCRIPT ANSWERS [ARGUMENT...]
ANSWERS uses backslash escapes, for example '2\\ny\\n'. Prints the session and
exits with the script's status.
"""
import os
import pty
import sys

script, answers, arguments = sys.argv[1], sys.argv[2], sys.argv[3:]
pid, fd = pty.fork()
if pid == 0:
    os.execv('/bin/bash', ['/bin/bash', script, *arguments])
os.write(fd, answers.encode().decode('unicode_escape').encode())
output = b''
try:
    while True:
        block = os.read(fd, 65536)
        if not block:
            break
        output += block
except OSError:
    pass
_, status = os.waitpid(pid, 0)
sys.stdout.write(output.decode(errors='replace'))
sys.exit(os.waitstatus_to_exitcode(status))
