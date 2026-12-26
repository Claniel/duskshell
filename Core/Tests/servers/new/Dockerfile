# A server of today. Only for the tests: the passwords below are public.
FROM debian:trixie-slim
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    openssh-server tmux screen fish tcsh procps iproute2 ncurses-term libpam-google-authenticator >/dev/null \
    && rm -rf /var/lib/apt/lists/*
COPY setup.sh start.sh /
RUN sh /setup.sh
CMD ["sh", "/start.sh"]
