"""What a test cannot do from inside the phone: change the key of the server, cut the connection, read the clipboard."""
import fcntl
import http.server
import os
import pathlib
import pty
import struct
import subprocess
import termios
import threading
import time
import urllib.parse

KEYS = "/Users/dusktest/.ssh/authorized_keys"
big = {}


def run(*command):
    # On a busy Mac the simulator sometimes does not answer. Asking again helps.
    for _ in range(4):
        try:
            return subprocess.run(command, capture_output=True, text=True, timeout=10).stdout
        except subprocess.TimeoutExpired:
            pass
    return ""


def as_user(script):
    return run("sudo", "-u", "dusktest", "-H", "sh", "-c", script).strip()


def screen_size():
    return run("sudo", "sh", "-c", "stty size < $(cat /Users/dusktest/window-tty)").strip()


def big_screen():
    """Somebody at a computer with a big window, 200 letters wide, in a session of `screen` with the name work."""
    as_user("screen -S work -X quit")
    inside, outside = pty.openpty()
    name = os.ttyname(outside)
    fcntl.ioctl(outside, termios.TIOCSWINSZ, struct.pack("HHHH", 50, 200, 0, 0))
    run("sudo", "chown", "dusktest", name)
    shell = "tty > ~/window-tty; PS1='big$ ' exec bash --norc"
    subprocess.Popen(["sudo", "-u", "dusktest", "-H", "env", "TERM=xterm-256color", "screen", "-S", "work", "sh", "-c", shell],
                     stdin=outside, stdout=outside, stderr=outside, start_new_session=True,
                     preexec_fn=lambda: fcntl.ioctl(0, termios.TIOCSCTTY, 0))

    def read():
        try:
            while os.read(inside, 65536):
                pass
        except OSError:
            pass
    threading.Thread(target=read, daemon=True).start()
    big["keyboard"] = inside
    size = ""
    for _ in range(40):
        time.sleep(0.25)
        size = screen_size()
        if size == "50 200":
            break
    return size


class Control(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        path, _, argument = self.path.partition("?")
        answer = "ok"
        if path == "/newkey":
            run("sudo", "sh", "-c", "kill $(cat /tmp/sshd/pid); rm -f /tmp/sshd/key /tmp/sshd/key.pub; "
                "ssh-keygen -q -t ed25519 -N '' -f /tmp/sshd/key; sleep 0.3; "
                "/usr/sbin/sshd -f /tmp/sshd/config -E /tmp/sshd.log")
        elif path == "/cut":
            run("sudo", "pkill", "-KILL", "-u", "dusktest", "sshd")
            run("sudo", "pkill", "-KILL", "-f", "sshd.*dusktest")
        elif path == "/fingerprint":
            answer = run("sudo", "ssh-keygen", "-lf", "/tmp/sshd/key.pub").split()[1]
        elif path == "/authorize":
            line = run("xcrun", "simctl", "pbpaste", argument)
            subprocess.run(["sudo", "-u", "dusktest", "sh", "-c", "umask 077; mkdir -p ~dusktest/.ssh; cat >> ~dusktest/.ssh/authorized_keys"],
                           input=line + "\n", text=True)
        elif path == "/bigscreen":
            answer = big_screen()
        elif path == "/screensize":
            answer = screen_size()
        elif path == "/bigfits":
            os.write(big["keyboard"], b"\x01F")
        elif path == "/endscreen":
            as_user("screen -S work -X quit")
        elif path == "/nokeys":
            run("sudo", "rm", "-f", KEYS)
        elif path == "/keys":
            answer = run("sudo", "grep", "-c", "ssh-ed25519", KEYS).strip()
        elif path == "/copy":
            for phone in pathlib.Path("/tmp").glob("phone.*.ready"):
                name = pathlib.Path(str(phone).removesuffix(".ready")).read_text().strip()
                subprocess.run(["xcrun", "simctl", "pbcopy", name], input=urllib.parse.unquote(argument), text=True)
        elif path == "/face":
            phone, _, what = argument.partition("&")
            tell = ["xcrun", "simctl", "spawn", phone, "notifyutil"]
            if what == "enroll":
                run(*tell, "-s", "com.apple.BiometricKit.enrollmentChanged", "1")
                run(*tell, "-p", "com.apple.BiometricKit.enrollmentChanged")
            else:
                run(*tell, "-p", f"com.apple.BiometricKit_Sim.pearl.{what}")
                run(*tell, "-p", f"com.apple.BiometricKit_Sim.fingerTouch.{what}")
        elif path == "/clipboard":
            answer = run("xcrun", "simctl", "pbpaste", argument)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(answer.encode())

    def log_message(self, *_):
        pass


http.server.ThreadingHTTPServer(("127.0.0.1", 2300), Control).serve_forever()
