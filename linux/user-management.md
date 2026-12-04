# User management

| User | Group | Job |
|---|---|---|
| dev1, dev2 | developers | change application files |
| ops1 | devops | manage application files and configuration |
| mon1 | monitoring | read logs only |
| companyapp | (service account, no login) | runs the app, writes logs |

```bash
sudo ./linux/setup-users.sh
id dev1
getent group developers devops monitoring
sudo passwd dev1            # set passwords yourself; never put them in Git
```

Manual equivalent: `groupadd developers`, `useradd -m -s /bin/bash dev1`, `usermod -aG developers dev1`.
Always use `-aG`. Without `-a`, the user is removed from their other supplementary groups.
