#!/bin/bash
# A real sshd on the Mac of GitHub, only reachable from itself, with a user whose password exists only for this run.
set -euo pipefail
password=$(openssl rand -hex 9)
echo "::add-mask::$password"
sudo sysadminctl -addUser dusktest -fullName dusktest -shell /bin/bash -password "$password" 2>/dev/null
sudo createhomedir -c -u dusktest > /dev/null 2>&1 || true
sudo dseditgroup -o edit -a dusktest -t user com.apple.access_ssh 2>/dev/null || true
home=/Users/dusktest
sudo tee $home/.bash_profile > /dev/null <<'P'
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 BASH_SILENCE_DEPRECATION_WARNING=1
export PATH=/opt/homebrew/bin:$PATH
PS1='dusk:\W\$ '
P
sudo tee $home/signs.txt > /dev/null <<'S'
⏺ notes.txt
  ⎿  42 lines
✻ Copying… (12s · ↑ 1.2k)
  ☐ first  ☒ second  ✔ third  ◐ fourth
╭──────────────────────────────────╮
│ ❯ Напиши нещо                    │
╰──────────────────────────────────╯
  ⏵⏵ last row ↵ ⇧⇥
🌇 👍🏽 日本語 é ★ ⚠ ↯ ⠋⠙⠹ █▓▒░ ▁▂▃▄▅▆▇
S
sudo touch $home/a-very-long-file-name-that-nobody-wants-to-type.txt $home/.hushlogin
sudo chown -R dusktest $home/.bash_profile $home/.hushlogin $home/signs.txt $home/a-very-long-file-name-that-nobody-wants-to-type.txt

mkdir -p /tmp/sshd
ssh-keygen -q -t ed25519 -N '' -f /tmp/sshd/key
cat > /tmp/sshd/config <<C
Port 2222
ListenAddress 127.0.0.1
HostKey /tmp/sshd/key
PidFile /tmp/sshd/pid
UsePAM yes
PasswordAuthentication yes
AllowUsers dusktest
AuthorizedKeysFile .ssh/authorized_keys .helper_keys
AcceptEnv LANG
C
chmod 700 /tmp/sshd
sudo chown -R root /tmp/sshd
sudo /usr/sbin/sshd -f /tmp/sshd/config -E /tmp/sshd.log
# Homebrew sometimes stumbles on a Mac that has just started.
for _ in 1 2 3; do
  command -v tmux > /dev/null && break
  brew install --quiet tmux > /dev/null || sleep 10
done
command -v tmux > /dev/null
python3 Tools/ci/control.py > /tmp/control.log 2>&1 &
{
  echo "TEST_RUNNER_DUSK_PASSWORD=$password"
  echo "TEST_RUNNER_DUSK_USER=dusktest"
} >> "$GITHUB_ENV"
for _ in $(seq 60); do
  nc -z 127.0.0.1 2222 && nc -z 127.0.0.1 2300 && echo "server is up" && exit 0
  sleep 1
done
cat /tmp/control.log
exit 1
