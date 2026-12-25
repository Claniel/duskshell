set -e
mkdir -p /run/sshd /hidden
# tmux is only found by those who have it in ~/bin. So there are people with and without it.
mv /usr/bin/tmux /hidden/tmux
# A shell writes its history when it ends, so the tests that look at it have people of their own.
for who in tester plain fisher cshell hist-bash hist-tmux hist-one hist-keys hist-fish hist-csh; do
  useradd -m -s /bin/bash $who
  echo "$who:correct horse" | chpasswd
done
useradd -m -s /bin/bash ivan
echo "ivan:Тайна-42 ѝ" | chpasswd
echo "root:correct horse" | chpasswd
chsh -s /usr/bin/fish fisher
chsh -s /bin/tcsh cshell
chsh -s /usr/bin/fish hist-fish
chsh -s /bin/tcsh hist-csh
for who in tester fisher cshell hist-tmux; do
  mkdir -p /home/$who/bin && ln -s /hidden/tmux /home/$who/bin/tmux && chown -R $who: /home/$who
done
# A .bashrc that talks, as many do.
echo 'echo "Hello from .bashrc"; echo "=nonsense"' > /tmp/rc && cat /home/tester/.bashrc >> /tmp/rc
cp /tmp/rc /home/tester/.bashrc
# One time codes, eight digits each.
{
  echo "JBSWY3DPEHPK3PXP"; echo '" TOTP_AUTH'
  i=0; while [ $i -lt 90 ]; do echo $((10000000 + i)); i=$((i + 1)); done
} > /home/ivan/.google_authenticator
chmod 400 /home/ivan/.google_authenticator; cp -p /home/ivan/.google_authenticator /home/ivan/codes; chown -R ivan: /home/ivan
printf 'auth required pam_unix.so\nauth required pam_google_authenticator.so\naccount required pam_unix.so\nsession required pam_unix.so\n' > /etc/pam.d/sshd-code

base() {
  cat <<C
PidFile /run/sshd-$1.pid
Port $1
UsePAM yes
PermitRootLogin yes
AcceptEnv LANG LC_* COLORTERM
AuthorizedKeysFile .ssh/authorized_keys
MaxStartups 200
PerSourcePenalties no
MaxSessions 20
C
}
key='HostKey /etc/ssh/ssh_host_ed25519_key'
{ base 22; echo "$key"; echo 'HostKey /etc/ssh/ssh_host_ecdsa_key'; } > /etc/ssh/t22
{ base 2201; echo "$key"; echo 'Ciphers aes256-ctr'; } > /etc/ssh/t2201
{ base 2202; echo 'HostKey /etc/ssh/ssh_host_rsa_key'; } > /etc/ssh/t2202
{ base 2203; echo "$key"; echo 'PasswordAuthentication no'; echo 'KbdInteractiveAuthentication yes'; } > /etc/ssh/t2203
{ base 2204; echo "$key"; echo 'PasswordAuthentication no'; echo 'KbdInteractiveAuthentication no'; } > /etc/ssh/t2204
{ base 2205; echo "$key"; echo 'AuthenticationMethods publickey,password'; } > /etc/ssh/t2205
{ base 2206; echo "$key"; echo 'RekeyLimit 64K'; } > /etc/ssh/t2206
{ base 2207; echo "$key"; echo 'ClientAliveInterval 1'; echo 'ClientAliveCountMax 3'; } > /etc/ssh/t2207
{ base 2208; echo "$key"; echo 'PasswordAuthentication no'; echo 'KbdInteractiveAuthentication yes'; echo 'PAMServiceName sshd-code'; } > /etc/ssh/t2208
printf 'Добре дошъл!\n\033]0;bad title\007Second line\n' > /etc/ssh/banner
{ base 2209; echo "$key"; echo 'Banner /etc/ssh/banner'; } > /etc/ssh/t2209
{ base 2210; echo 'HostKey /etc/ssh/ssh_host_ecdsa_key'; } > /etc/ssh/t2210
{ base 2211 | sed 's/^MaxSessions.*/MaxSessions 1/'; echo "$key"; } > /etc/ssh/t2211
{ base 2212; echo "$key"; echo 'PermitTTY no'; } > /etc/ssh/t2212
