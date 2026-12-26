# The oldest server that still has encryption we can use: OpenSSH 6.6 and tmux 1.8, from 2014.
FROM ubuntu:14.04
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    openssh-server tmux screen procps ncurses-term >/dev/null && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /var/run/sshd && useradd -m -s /bin/bash tester && echo "tester:correct horse" | chpasswd \
    && useradd -m -s /bin/bash hist-old && echo "hist-old:correct horse" | chpasswd \
    && useradd -m -s /bin/bash screen-old && echo "screen-old:correct horse" | chpasswd \
    && ssh-keygen -A && locale-gen en_US.UTF-8 >/dev/null 2>&1 || true
CMD ["/usr/sbin/sshd", "-D", "-o", "MaxStartups=200", "-o", "PidFile=/var/run/sshd.pid"]
