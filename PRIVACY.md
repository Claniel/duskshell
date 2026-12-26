# Privacy

Duskshell collects nothing. There is no account, no advertising, no statistics and no server of ours.

* What you type goes to one place only: the server that you have entered yourself, encrypted with SSH.
* Names, addresses and fingerprints of your servers and your saved commands are stored on your phone. They are part of your own backup, if you make one.
* Passwords and secret keys lie in the Keychain, only on that phone and only while it is unlocked. They are in no backup.
* The history of a server is read through your own login: when you open it, and for the suggestions when you type a command. It stays in the memory of the app while the terminal is open and is never stored on the phone. If you switch the suggestions off, it is only read when you open it.
* For the suggestions the app also remembers, in the same way, the commands that you type in an open terminal. What the server does not show while you type it, such as a password, is not used and not kept.
* The app asks your server which sessions of `screen` and `tmux` are running, and which programs have a terminal there, to suggest names and to fit a shared `screen` to your phone. The answers are used at once and not stored.
* If you choose "Use a key instead of the password", the app adds one line, the public half of the new key, to `~/.ssh/authorized_keys` on your server.
* The saved password of a server is typed for you (for `sudo`) only when you ask for it, after Face ID or the code of the phone.
* The clipboard is only read when you choose Paste.
* We keep no data, so there is nothing that we could delete. If you delete the app, everything of it on the phone is gone.

Questions: [Issues](https://github.com/Claniel/duskshell/issues). Everybody can read them, so never write addresses or passwords there.
