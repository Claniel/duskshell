mkdir -p /run/sshd
for config in /etc/ssh/t2*; do /usr/sbin/sshd -t -f $config && /usr/sbin/sshd -E /var/log/ssh.log -f $config; done
exec tail -f /dev/null
