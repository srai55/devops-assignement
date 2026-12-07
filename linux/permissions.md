# Permissions

| Folder (/opt/company-app/) | Owner:group, mode | developers | devops | monitoring | others |
|---|---|---|---|---|---|
| app | root:developers 2770 | read/write | read/write (ACL) | none | none |
| config | root:devops 2770 | none | read/write | none | none |
| logs | companyapp:devops 2770 | none | read/write | read only (ACL) | none |
| backups | root:devops 2750 | none | read folder; archives are root only | none | none |

- **setgid (the 2 in 2770):** new files get the folder's group.
- **ACL:** gives a second group access. **Default ACL (-d):** new files inherit it.
- On a file with an ACL, the "group" bits shown by `ls -l` are the **ACL mask**. `chmod 640` can silently cut a group down to read only.
- Test: `sudo ./linux/test-permissions.sh` (output in `../evidence/01-permissions.txt`).

## Issue: developer is in the group but cannot modify a file

Reproduce and fix: `sudo ./linux/reproduce-permission-issue.sh` (output in `../evidence/02-permission-fix.txt`).

| Check | Command | Possible cause |
|---|---|---|
| Is the group active in this session? | `id` (compare with `id dev1`) | added to group but not logged in again |
| File owner and mode | `ls -l file` | wrong group or no group write |
| ACL and mask | `getfacl file` | mask removes write |
| Every parent folder | `namei -l /full/path` | missing `x` on a folder |
| Immutable flag | `lsattr file` | `chattr +i` was set |
| Read-only disk | `findmnt -T file`, `df -h` | mounted `ro` or disk full |

**Root cause in the reproduction:** the file was created elsewhere by root and moved in with `mv`, which keeps the old owner `root:root` and mode `644`. setgid applies only to files *created* in the folder.

**Fix:** `chgrp developers file && chmod 660 file`, then restore the ACL entries. No `chmod 777`.
