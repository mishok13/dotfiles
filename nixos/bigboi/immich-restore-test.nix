{
  config,
  lib,
  pkgs,
  ...
}:

let
  pg = config.services.postgresql.finalPackage;
  backups = "${config.services.immich.mediaLocation}/backups";
  script = pkgs.writeShellApplication {
    name = "immich-restore-test";
    runtimeInputs = [
      pg
      pkgs.coreutils
      pkgs.diffutils
      pkgs.findutils
      pkgs.gnugrep
      pkgs.gawk
      pkgs.gzip
    ];
    text = ''
      backups=''${IMMICH_BACKUPS_DIR:-${backups}}
      work=$STATE_DIRECTORY

      latest=$(find "$backups" -maxdepth 1 -name 'immich-db-backup-*.sql.gz' -printf '%T@ %p\n' | sort -nr | head -n1 | cut -d' ' -f2-)
      test -n "$latest"
      age=$(( $(date +%s) - $(stat -c %Y "$latest") ))
      echo "newest dump: $latest (''${age}s old)"
      test "$age" -le 93600

      export PGHOST=$work/sock PGPORT=5499 PGUSER=postgres
      rm -rf "$work/data" "$work/sock"
      mkdir -p "$work/sock"
      trap 'pg_ctl -D "$work/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$work/data" "$work/sock"' EXIT

      initdb -D "$work/data" -U postgres --encoding=UTF8 --locale=C --auth=trust >/dev/null
      pg_ctl -D "$work/data" -w -l "$work/pg.log" \
        -o "-c listen_addresses= -c unix_socket_directories=$work/sock -c shared_preload_libraries=vchord.so -c fsync=off" start >/dev/null

      psql -d postgres -qc 'CREATE ROLE immich LOGIN' -c 'CREATE DATABASE immich OWNER immich'
      gunzip -c "$latest" | psql -d immich -q -v ON_ERROR_STOP=1 --single-transaction -o /dev/null
      echo "restore finished without errors"

      counts() {
        psql "$@" -d immich -Atc "select table_name || ' ' || (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from public.%I', table_name), false, true, ''')))[1]::text from information_schema.tables where table_schema = 'public' and table_type = 'BASE TABLE' order by 1"
      }
      counts -h /run/postgresql -p 5432 -U immich > "$work/live.txt"
      counts > "$work/restored.txt"

      diff <(cut -d' ' -f1 "$work/live.txt") <(cut -d' ' -f1 "$work/restored.txt")
      echo "tables: $(wc -l < "$work/live.txt") in live and restored"

      for t in asset asset_file album person asset_face; do
        live=$(awk -v t="$t" '$1 == t { print $2 }' "$work/live.txt")
        restored=$(awk -v t="$t" '$1 == t { print $2 }' "$work/restored.txt")
        echo "$t: live=$live restored=$restored"
        test $(( live > restored ? live - restored : restored - live )) -le $(( live / 100 + 5 ))
      done

      hits=$(psql -d immich -Atc 'set vchordrq.probes = 1; select count(*) from (select "assetId" from smart_search order by embedding <=> (select embedding from smart_search limit 1) limit 5) s' | tail -n1)
      echo "vector search rows: $hits"
      test "$hits" = 5
      echo "restore test passed"
    '';
  };
in
{
  systemd.services.immich-restore-test = {
    description = "Restore newest immich database dump into a throwaway database and compare it with the live one";
    requires = [ "postgresql.target" ];
    after = [ "postgresql.target" ];
    unitConfig.RequiresMountsFor = [ config.services.immich.mediaLocation ];
    serviceConfig = {
      Type = "oneshot";
      User = config.services.immich.user;
      Group = config.services.immich.group;
      StateDirectory = "immich-restore-test";
      ExecStart = lib.getExe script;
      TimeoutStartSec = "30min";
      Nice = 10;
      IOSchedulingClass = "idle";
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };

  systemd.timers.immich-restore-test = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "04:00";
      Persistent = true;
    };
  };
}
