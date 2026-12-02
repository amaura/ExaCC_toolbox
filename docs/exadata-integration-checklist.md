# Real Exadata integration checklist

Use this checklist after the fixture suite passes. Run it as `oracle` on a
non-production ExaCC/ExaCS cluster with at least two nodes. Record the toolbox
version, cluster name, node names, database/GI versions, and selected CDB before
testing.

## Prerequisites and activation

- [ ] `bash --version` reports 4.2 or newer on every node.
- [ ] Oracle Database and Grid Infrastructure are supported 19c or 23ai homes.
- [ ] A checkout exists on every node. Also test differing absolute checkout
      paths: each node sources its own `shell/init.bash`, and remote operations
      resolve that node-local `exatb` through `bash -lc` and `PATH`.
- [ ] Both `~/.bash_profile` and `~/.bashrc` source `shell/init.bash` on every
      node; repeated sourcing neither duplicates `PATH`/`SQLPATH` nor changes
      existing unrelated shell state.
- [ ] From every node, `ssh -o BatchMode=yes -o StrictHostKeyChecking=yes NODE
      true` succeeds for every other `olsnodes` name without interaction.
- [ ] `ssh NODE 'bash -lc "type exatb"'` resolves the activated toolbox.
- [ ] `exatb doctor` reports no unexpected failure.
- [ ] Introducing a deliberate custom-alias collision makes activation fail and
      leaves aliases, `PATH`, and `SQLPATH` exactly as they were; remove it after
      the check.

## Discovery, CRS, ADR, and patching

- [ ] `exatb dbs` agrees with valid `/home/oracle/*.env` files and handles a
      deliberately malformed file. If discovery sources a trusted env file, it
      does so only in an isolated subshell and never mutates the caller.
- [ ] `exatb nodes` uses the active Grid home's `olsnodes`, lists every node once,
      and marks the current node local and the others remote.
- [ ] After `exatb use CDB`, `exatb env` reports the five expected variables and
      `/u02/app/oracle` as `ORACLE_BASE`.
- [ ] `exatb db status CDB` and `exatb db status --all` agree with the
      selected database's **ORACLE_HOME** `srvctl status database`, including
      when GI is 26ai and the database is 19c. GI-home `srvctl` is not selected.
- [ ] `exatb services CDB` and `exatb services --all` agree with
      each selected database's `ORACLE_HOME/bin/srvctl status service` and handle
      a database with no configured service.
- [ ] `exatb adr homes` agrees with `adrci show homes`; problem and incident
      output is scoped to the selected database and handles an empty result.
- [ ] `exatb patches --db` identifies the selected DB home and its OPatch
      inventory; `--grid` identifies the Grid home. The unqualified command
      reports both without changing either home.
- [ ] Any suggested remediation is displayed only; no suggestion is executed.

## Alert logs and remote cleanup

- [ ] `exatb alert path` resolves the selected local instance and
      lowercase-unique-name ADR trace path, including mixed-case input values.
- [ ] `exatb alert tail --lines 5` shows five initial lines and follows new local
      messages; invalid line counts fail before starting `tail`.
- [ ] `exatb alert cd` changes the caller's directory, not a child process.
- [ ] `exatb alert tail-all --lines 5` starts local and remote followers
      concurrently and labels interleaved lines with their source node.
- [ ] Append recognizable test messages to at least two instance alert logs (or
      wait for safe natural messages) and confirm neither node starves the other.
- [ ] Press `Ctrl-C` and verify local `tail` plus all remote SSH/tail processes
      exit promptly (`ps` on every node). Repeat after one SSH target is made
      unavailable: its labelled failure must appear without stopping healthy
      followers, then `Ctrl-C` must still clean up every remaining child.
- [ ] Before `tail-all`, install recognizable INT/TERM/EXIT traps in the caller.
      After `Ctrl-C` in both the normal and dead-SSH cases, confirm the activated
      caller shell is still alive and its original traps remain unchanged.
- [ ] A missing `known_hosts` entry and a password-required target fail closed;
      neither condition opens an interactive prompt.

## Oracle client wrappers and SQL shortcuts

- [ ] Wrapper argument forwarding is exact for SQL*Plus, SQLcl, and OraTop,
      including an argument containing whitespace.
- [ ] `exatb dg lag` connects with `/` and runs `show configuration lag`.
- [ ] `exatb oratop` executes the selected home's
      `suptools/oratop/oratop -f -r / as sysdba`.
- [ ] In both SQL*Plus and SQLcl, run `@p`: numbered choices are listed, a valid
      number changes the current container, and `0`/Enter, invalid input, or a
      closed target leaves/restores the original container. Also test CDB root,
      a non-CDB, an active transaction, and a database with one PDB.
- [ ] Run every packaged shortcut in both clients. Confirm layout remains useful
      in the expected terminal width and scripts restore client settings where
      appropriate.
- [ ] Exercise `@awr`, `@awrrac`, `@ashrpt`, `@addm`, `@sqlmonrpt`, `@ash`,
      `@topsql`, and `@sqlmon` with Diagnostic/Tuning Pack access and with cases
      that have no qualifying snapshots/samples/executions.
- [ ] Add a metadata-headed user SQL file under `~/.config/exatb/sql`; confirm it
      is listed and callable from both clients. Confirm user SQL precedes the
      packaged SQL directory in `SQLPATH`.
- [ ] Put a harmless `p.sql` in the current directory, confirm Oracle's current-
      directory precedence shadows packaged `@p`, then remove it.

## Failure and compatibility passes

- [ ] Repeat database-dependent commands with no env loaded, a missing env file,
      wrong `ORACLE_BASE`, nonexistent `ORACLE_HOME`, and a stale `ORACLE_SID`;
      each fails with an actionable message and no partial shell mutation.
- [ ] Test one 19c deployment and one 23ai deployment when available, including
      RAC node-name and instance-name differences.
- [ ] Confirm output and failures do not expose passwords, wallet contents,
      private keys, connect descriptors, or unrelated environment secrets.
