"""Gives every file a date that comes from its contents. A fresh checkout makes all files look new, and Xcode
would then compile everything again; like this it compiles only what changed since the build it is given."""
import os, subprocess
for line in subprocess.check_output(["git", "ls-files", "-sz"], text=True).split("\0"):
    if line:
        meta, path = line.split("\t", 1)
        t = 1_400_000_000 + int(meta.split()[1][:7], 16) % 200_000_000
        if os.path.isfile(path): os.utime(path, (t, t))
