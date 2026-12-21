# Secrets

One sops file per machine, `<machine>.yaml`, encrypted to that machine's
decrypt key, the master decrypt key and the recovery decrypt key. Files are
added and edited only on the core (the Pi). A machine whose file isn't here
yet builds, but its secrets stay missing until the file is added.
