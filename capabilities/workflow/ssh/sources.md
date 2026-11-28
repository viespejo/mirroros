# SSH agent sources

Story 4.6 identity and access DEC-016 through DEC-019 govern this step. Package facts are from the Arch
repositories and tagged packaging sources, not the development host. Versions document the inspected packages;
configure does not pin them.

- Arch `extra/gcr-4` [4.4.1-1](https://gitlab.archlinux.org/archlinux/packaging/packages/gcr-4/-/tree/4.4.1-1)
  ships `gcr-ssh-agent.socket` and `gcr-ssh-agent.service` as user units. The
  [socket](https://gitlab.gnome.org/GNOME/gcr/-/raw/4.4.1/gcr/gcr-ssh-agent.socket.in) listens at `%t/gcr/ssh`
  and sets `SSH_AUTH_SOCK=%t/gcr/ssh` in the user manager with `systemctl --user set-environment`.
  The explicit declaration shares the dependency already brought in by `desktop/portal`.
- Arch `extra/gnome-keyring` [1:51.1-1](https://gitlab.archlinux.org/archlinux/packaging/packages/gnome-keyring/-/tree/1-51.1-1)
  builds without its SSH component (the upstream Meson default is off). Its install script enables only
  `gnome-keyring-daemon.socket`. Arch `extra/gcr` [3.41.2-2](https://gitlab.archlinux.org/archlinux/packaging/packages/gcr/-/tree/3.41.2-2)
  explicitly disables its SSH agent in favor of gcr-4. The portal keyring configuration is unchanged.
- Arch `core/openssh` [10.6p2-1](https://gitlab.archlinux.org/archlinux/packaging/packages/openssh/-/tree/10.6p2-1)
  ships `ssh-agent.socket` and `ssh-agent.service` without exporting `SSH_AUTH_SOCK`. Its socket uses
  `%t/ssh-agent.socket` and checks `ConditionEnvironment=!SSH_AGENT_PID`. Neither package globally enables
  its SSH agent.

The enable-only user link and the managed per-user `environment.d` file follow DEC-017. The environment file
makes the socket address available at login independently of socket start order. Configure stops on competing
OpenSSH unit enablement or another `SSH_AUTH_SOCK` assignment; it does not disable competing units, read keys,
modify SSH client configuration, or inspect arbitrary shell startup files.
