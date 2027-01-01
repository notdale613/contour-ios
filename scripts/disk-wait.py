#!/usr/bin/env python3
"""Says whether a crash report shows an app that was waiting for the Mac's disk: disk-wait.py <report.ips> ...
Ends with 0 only when every report does. Such a freeze is the test Mac's, any other one is the app's."""
import json, sys
READS = {'read', 'pread', '__read_nocancel', '__pread_nocancel', 'open', '__open', '__open_nocancel', 'stat', 'stat64', 'fstat64', 'lstat64', 'getattrlist', '__getdirentries64', 'access', 'mmap', '__mmap'}
ok = len(sys.argv) > 1
for f in sys.argv[1:]:
    d = json.loads(open(f).read().split('\n', 1)[1])
    main = next((t for t in d['threads'] if t.get('queue') == 'com.apple.main-thread'), {'frames': []})
    top = main['frames'][0] if main['frames'] else {}
    image = d['usedImages'][top['imageIndex']].get('name', '?') if top else '?'
    s = {k: v.get('value') for k, v in main.get('threadState', {}).items() if isinstance(v, dict)}
    # trap 14 is a page that is not in memory yet; without the "bad access" of a crash it is being fetched
    paged = s.get('trap') == 14 and not main.get('triggered') and not image.startswith('Contour')
    # Apple's store of symbols and colours tells the kernel which part of its file it is about to read
    after = main['frames'][1] if len(main['frames']) > 1 else {}
    page = top.get('symbol') == 'madvise' and after.get('symbol') == '_ReadPage' and d['usedImages'][after['imageIndex']].get('name') == 'CoreUI'
    wait = page or (image == 'libsystem_kernel.dylib' and top.get('symbol') in READS) or paged
    print(f"{f.split('/')[-1]}: the main thread was in {image} {top.get('symbol', '?')}: {'waiting for the disk of this Mac' if wait else 'NOT a disk wait'}")
    ok = ok and wait
sys.exit(0 if ok else 1)
