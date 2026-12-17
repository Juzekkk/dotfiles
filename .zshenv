# ~/.zshenv -- read by every zsh there is: interactive, scripts, `ssh host cmd`.
# So it stays one line. PATH is in ~/.profile.
#
# Ubuntu's /etc/zsh/zshrc runs its own uncached compinit unless this is set;
# ~/.zshrc runs a cached one.
#
# Installers like rustup append `. "$HOME/.cargo/env"` here. That line is not
# needed (.profile puts ~/.cargo/bin on PATH) and breaks every zsh on a
# machine without rustup, so install.sh tells them not to.
skip_global_compinit=1
