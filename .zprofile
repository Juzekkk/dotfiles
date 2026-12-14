# ~/.zprofile -- login zsh. One job: inherit PATH and exports from .profile.
# `emulate sh` so POSIX syntax in that file parses the way it expects.
emulate sh -c '. ~/.profile'
