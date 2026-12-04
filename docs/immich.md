# Immich on bigboi

## What runs

NixOS services on bigboi (`nixos/bigboi.nix`): `immich-server`, `immich-machine-learning`, `postgresql` (pinned to 17), `redis-immich`. Caddy serves `https://immich.mishok13.me` and forwards to `localhost:2283`. Port 2283 is closed to the network.

The Immich version is whatever nixpkgs ships. Read the Immich release notes before updating `flake.lock`.

## Where the data is

| What | Where | Notes |
|---|---|---|
| Photos and videos | `/mnt/media/immich` (HDD) | Owned by `immich`, mode `700`. Not readable over Samba or NFS. |
| Database | `/var/lib/postgresql/17` (NVMe) | Created with data checksums. |
| Model cache | `/var/cache/immich` | Downloads again by itself if lost. |
| Settings | Immich web UI | Stored in the database. |

`thumbs/` is not backed up. Immich can rebuild it (Administration, Jobs, thumbnails, "Missing").

## Backups

1. **Database dump.** Immich writes one every day at 20:30 to `/mnt/media/immich/backups` and keeps the last 14. Set in the web UI (Administration, Settings, Database Dump Settings).
2. **Restic copy.** Every day at 21:00 `restic-backups-immich` copies `/mnt/media/immich` (without `thumbs/`) to the restic server on clydesdale. It keeps 7 daily, 4 weekly and 6 monthly copies and checks 2% of the stored data each time.
   - The repository is `rest:http://100.99.75.13:8000/bigboi/immich`.
   - The repository password is in sops (`resticImmichPassword`) and in 1Password. Without it the backup cannot be read.
   - The server login is in sops (`resticRestPassword`).
   - clydesdale must be awake. If it is asleep the backup fails and the "service failed" alert fires.
   - This is a temporary target. Replace it with Hetzner, Backblaze or Google Drive. Only `repository`, the environment file and the password change.

### clydesdale restic server

Home Manager user service `restic-rest-server` (`home-manager/restic-server.nix`). It listens on the Tailscale address only and stores data in `~/backups/restic`. One-time setup:

```
sudo loginctl enable-linger mishok13
htpasswd -B -c ~/backups/restic/.htpasswd bigboi
```

Use the `resticRestPassword` value as the password.

## Restore test

`immich-restore-test` runs every day at 04:00. It loads the newest database dump into a throwaway database (same Postgres package, private folder, no network) and compares it with the live one.

It fails when:
- the newest dump is older than 26 hours,
- loading the dump hits any error,
- the table lists differ,
- the counts of `asset`, `asset_file`, `album`, `person` or `asset_face` differ by more than 1%,
- a vector search through the index returns fewer than 5 rows.

A failure shows up as the "service failed" alert in Telegram. Run it by hand with `just immich-restore-test`.

It does not test the photo files. Check those by restoring a sample from restic (see below).

## Restore the database

Do not use the "Restore" button in the Immich web UI. It deletes the tables and reloads them as the `immich` user, which is not allowed to recreate some extensions here.

Use a dump made after the move to NixOS (name ends in `-pg17.12.sql.gz`). Older dumps belong to the previous container setup.

```
sudo systemctl stop immich-server
sudo -u postgres dropdb immich
sudo systemctl restart postgresql-setup
sudo bash -c 'gunzip -c /mnt/media/immich/backups/<dump>.sql.gz | sudo -u postgres psql -d immich -v ON_ERROR_STOP=1 --single-transaction -o /dev/null'
sudo systemctl start immich-server
```

`postgresql-setup` creates the empty database, sets its owner and installs the extensions. The load stops at the first error and then changes nothing.

If the dump file is gone, take one from restic first:

```
sudo restic-immich restore latest --target / --include /mnt/media/immich/backups
```

Afterwards check the web UI, search, people and a new upload.

## Restore photos and videos

```
sudo systemctl stop immich-server
sudo restic-immich snapshots
sudo restic-immich restore latest --target / --include /mnt/media/immich/upload --include /mnt/media/immich/encoded-video
sudo chown -R immich:immich /mnt/media/immich
sudo chmod -R go-rwx /mnt/media/immich
sudo systemctl start immich-server
```

`--target /` puts files back at their original paths. Leave out `--include` to restore everything. Then run the "Missing" job for thumbnails.

To restore on another machine, install restic, set `RESTIC_REPOSITORY` and `RESTIC_PASSWORD`, and restore to any `--target` folder.

## Upgrading

- Immich: read the release notes for every version in between. Take a database dump first (`sudo -u postgres pg_dump -Fc immich`) and run `just immich-restore-test` before and after.
- Postgres: the package is pinned to 17. A new major version needs a dump and a restore by hand. Dump with the old version, change the pin, switch, and restore as above. Changing the pin alone starts a new, empty database in a new folder (`/var/lib/postgresql/<version>`).

## Rollback copies from the move to NixOS

These can be deleted once everything has been running fine for about 2 weeks:
- `/mnt/media/immich-db`, `/mnt/media/immich-db.pre-v3.0.3`, `/mnt/media/immich-db.pre-v3.4.1`, `/mnt/media/immich-db.pre-nix` (old container database folders)
- `/mnt/media/immich-migration` (dumps)
- Docker volume `store_model-cache` and the old Immich images
