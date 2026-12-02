# ExaCC/ExaCS operator toolbox

`exatb` is a source-from-checkout Bash toolbox for Oracle Database and Grid
Infrastructure operators on Exadata Cloud@Customer (ExaCC) and Exadata Cloud
Service (ExaCS) database VMs. It makes routine discovery, alert-log, Data Guard,
SQL, ADR, patch, service, and instance checks consistent without changing the
Oracle installation.

The toolbox is deliberately read-oriented. A command that prints a possible
remediation never executes it. Fully known values are rendered as exact commands;
anything incomplete is visibly marked as a template with placeholders for the
operator to review.

## Requirements and activation

- Bash 4.2 or newer.
- Oracle Database and GI 19c or Oracle Database/GI 23ai.
- The `oracle` account and its normal Oracle/GI command access.
- A toolbox checkout readable on every cluster node. Its absolute path may
  differ between nodes.
- Passwordless SSH from `oracle` to every name reported by `olsnodes`, with every
  host key already present in `~/.ssh/known_hosts`.

Remote execution is intentionally strict: non-interactive SSH must succeed with
password prompting disabled and host-key checking enabled. The toolbox will not
accept a new host key, prompt for a password, or weaken SSH verification. Verify
the setup from each node, for example:

```bash
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes other-node true
```

There is no installer. Add each node's local absolute checkout path to **both
files on every node** (replace `/opt/exatb` below with the real path on that
node):

```bash
# ~/.bash_profile
source /opt/exatb/shell/init.bash

# ~/.bashrc
source /opt/exatb/shell/init.bash
```

Sourcing is idempotent. Both files are required: remote operations launch
`bash -lc` and resolve the node-local `exatb` through that login shell's `PATH`;
they do not assume matching checkout paths. Interactive/non-login shells also
need the functions and aliases. If `.bashrc` exits early for non-interactive
shells, put the source line before that guard. Activate the current shell with:

```bash
source /opt/exatb/shell/init.bash
exatb doctor
```

Activation prepends the checkout's `bin` directory to `PATH`, and prepends the
user then packaged SQL directories to `SQLPATH`. It is the activation function,
not a child process, that implements state-changing actions such as `exatb use`
and `exatb alert cd`.

## Oracle environment contract

For each CDB, `/home/oracle/<CDB>.env` is a trusted, sourceable shell file that
sets all of the following:

```text
ORACLE_UNQNAME   database unique name
ORACLE_SID       local instance SID
ORACLE_HOME      database Oracle home
TNS_ADMIN        network configuration directory
ORACLE_BASE      /u02/app/oracle
```

`ORACLE_BASE` must be exactly `/u02/app/oracle`. `exatb use <CDB>` validates the
file and required values, then sources that trusted file verbatim into the
current shell. Env files must be regular, non-symlink files owned by the current
user and not writable by group or others. Do not put unreviewed commands in an
environment file. Commands that depend on a selected database fail clearly when
this contract is not met.

## Command inventory

Run `exatb`, `exatb help`, or `exatb commands` for the built-in inventory and
descriptions. `exatb version` prints the toolbox version.

| Command | Purpose |
|---|---|
| `exatb dbs` | List databases described by the machine's Oracle env files. |
| `exatb nodes` | Locate the active Grid home, run its `olsnodes`, and identify local versus remote nodes. |
| `exatb env` | Show the selected and derived Oracle/toolbox environment. |
| `exatb doctor` | Check Bash, env files, Oracle/GI tools, SQL paths, and strict SSH prerequisites. |
| `exatb use <CDB>` | Validate and source `/home/oracle/<CDB>.env` in the current shell. |
| `exatb alert path` | Print the selected instance alert-log trace directory. |
| `exatb alert tail [--lines N]` | Follow the local alert log, initially showing `N` lines (default 100). |
| `exatb alert cd` | Change the current shell to the local alert-log directory. |
| `exatb alert tail-all [--lines N]` | Follow local and remote node alert logs concurrently, with node-labelled output and coordinated cleanup. |
| `exatb dg lag` | Run `dgmgrl /` and issue `show configuration lag`. |
| `exatb sqlplus` | Run `sqlplus / as sysdba`, forwarding extra arguments. |
| `exatb sqlcl` | Run SQLcl `sql / as sysdba`, forwarding extra arguments. |
| `exatb oratop` | Run `$ORACLE_HOME/suptools/oratop/oratop -f -r / as sysdba`, forwarding extra arguments. |
| `exatb db status [--all\|CDB]` | Show CRS database status for one CDB or all databases. |
| `exatb services [--all\|CDB]` | Show CRS-managed service status for one CDB or all databases. |
| `exatb adr homes` | List ADR homes. |
| `exatb adr problems` | List ADR problems for the selected database. |
| `exatb adr incidents` | List ADR incidents for the selected database. |
| `exatb patches [--db\|--grid]` | Report DB and/or Grid Oracle-home patch inventories. |

Database and service status always use the selected database's
`$ORACLE_HOME/bin/srvctl`, including the printed start/stop command templates.
With no selector, the loaded `ORACLE_HOME` is used; `CDB` and `--all` use the
home from each database's env file. The command fails for a missing executable
without falling back to GI or `PATH`. `exatb doctor` checks the loaded DB home's
`srvctl` as well. This supports different GI and database versions.

The usual alert trace directory is
`/u02/app/oracle/diag/rdbms/<lowercase ORACLE_UNQNAME>/$ORACLE_SID/trace`.
The toolbox derives the actual alert filename and verifies readability when the
file already exists; `tail -F` can also wait for a temporarily absent file.
Stop `tail-all` with `Ctrl-C`; the local and SSH-backed followers are terminated
together. A failed remote is labelled immediately while healthy node followers
continue until stopped.

### Default aliases

Aliases are installed only after the complete activation configuration passes
collision checks.

| Alias | Expansion | Description |
|---|---|---|
| `dbs` | `exatb dbs` | List local database env files. |
| `nodes` | `exatb nodes` | List local and remote cluster nodes. |
| `tal` | `exatb alert tail` | Follow the local alert log. |
| `cdal` | `exatb alert cd` | Enter the alert trace directory. |
| `talall` | `exatb alert tail-all` | Follow alert logs on all nodes. |
| `dglag` | `exatb dg lag` | Show Data Guard configuration lag. |
| `sqlp` | `exatb sqlplus` | Connect through SQL*Plus as SYSDBA. |
| `sqlc` | `exatb sqlcl` | Connect through SQLcl as SYSDBA. |
| `otop` | `exatb oratop` | Start OraTop as SYSDBA. |
| `dbuse` | `exatb use` | Select a CDB environment. |
| `dbstat` | `exatb db status` | Show CRS database status. |
| `dbstatall` | `exatb db status --all` | Run `srvctl status database -d <ORACLE_UNQNAME> -v` for each valid `/home/oracle/*.env` file. |
| `svcstatus` | `exatb services` | Show CRS service status. |
| `adrproblems` | `exatb adr problems` | List ADR problems. |
| `adrincidents` | `exatb adr incidents` | List ADR incidents. |
| `patches` | `exatb patches` | Show Oracle patch inventories. |

## Extending shell aliases

Put local customizations in `~/.config/exatb/aliases.bash`; never edit the
packaged activation script. The file is ordinary trusted Bash and exposes two
configuration functions:

```bash
# ~/.config/exatb/aliases.bash
exatb_alias al200 'exatb alert tail --lines 200' \
  'Follow the local alert log from the last 200 lines'

# Remove a packaged alias when it conflicts with a site convention.
exatb_unalias sqlc
```

Open a new shell after changing this file. Re-sourcing an already active
checkout is intentionally an idempotent no-op so it cannot overwrite aliases or
functions changed later in that interactive session. If initial activation
failed its preflight, correct the file and source `shell/init.bash` again.

Names, command text, and descriptions are staged before anything is changed.
Duplicate final alias definitions, invalid names, and collisions with an
already-defined shell alias, function, executable, or reserved toolbox entry
point abort activation transactionally: no partial alias, `PATH`, or `SQLPATH`
update is retained. Alias names such as `dbs` and `nodes` are legitimate
shortcuts for `exatb` subcommands; the subcommand tokens themselves are not
standalone command-name collisions. Resolve the reported conflict and source
`shell/init.bash` again.

## SQL shortcuts and extensions

Activation builds `SQLPATH` in this order:

1. `~/.config/exatb/sql`
2. the checkout's packaged `sql` directory
3. any pre-existing `SQLPATH`

Create `~/.config/exatb/sql/<name>.sql` with metadata comments at the top. The
filename and `exatb-name` must agree; invoke it as `@<name>` from SQL*Plus or
SQLcl.

```sql
-- exatb-name: mywaits
-- exatb-description: Show non-idle waits for this session
-- exatb-license: none

select event, wait_class, seconds_in_wait
from v$session
where sid = sys_context('USERENV', 'SID')
  and wait_class <> 'Idle';
```

The packaged shortcuts are:

| Shortcut | Purpose |
|---|---|
| `@p` | List PDBs, prompt for a numbered choice, validate it, and change the current container. |
| `@who` | Show current database, instance, container, and session identity. |
| `@pdbs` | Summarize PDB open state and restrictions. |
| `@sessions` | Show useful session details. |
| `@locks` | Show blockers and waiters. |
| `@longops` | Show monitored long-operation progress. |
| `@tbs` | Show tablespace utilization. |
| `@fra` | Show Fast Recovery Area utilization. |
| `@dg` | Show Data Guard runtime state and lag. |
| `@rac` | Show RAC instance state. |
| `@awr`, `@awrrac` | Generate single-instance or RAC AWR reports. |
| `@ashrpt` | Generate an ASH report. |
| `@addm` | Run/report ADDM analysis. |
| `@sqlmonrpt` | Generate a SQL Monitor report. |
| `@ash` | Inspect recent Active Session History. |
| `@topsql` | Rank SQL by selected workload metrics. |
| `@sqlmon` | Show monitored SQL executions. |

Diagnostic Pack and Tuning Pack shortcuts are always enabled because this
toolbox targets ExaCC/ExaCS, where the stated operating assumption is that both
packs are accessible. The scripts do not perform a license check; do not copy
them to an environment with different entitlements without reviewing usage.

`@p` accepts a displayed number; `0` or Enter cancels. It refuses to run on a
non-CDB or during an active transaction, excludes the seed, and only selects
CDB root or an open PDB. Cancellation, an invalid choice, or a non-open target
leaves (or restores) the original container.

Oracle clients search the current directory before `SQLPATH`. Therefore a local
`./p.sql` silently shadows the packaged `@p` (the same applies to every shortcut).
Check `pwd` and `ls ./p.sql` if behavior is unexpected, rename the local file, or
invoke the packaged script by its absolute checkout path.

## Troubleshooting

- **`exatb: command not found` over SSH:** source `shell/init.bash` from
  `~/.bash_profile` on the target node and confirm `ssh node 'bash -lc "type
  exatb"'`. Keep the `.bashrc` activation too.
- **Activation reports an alias conflict:** inspect `alias <name>`, then rename
  the custom alias or explicitly remove a packaged one with `exatb_unalias`.
  Activation deliberately leaves the previous shell state intact.
- **No databases are listed:** verify readable `/home/oracle/*.env` files and all
  five required assignments. `ORACLE_BASE` must be `/u02/app/oracle`.
- **Grid home cannot be found:** run `exatb doctor`; verify the local GI stack and
  the readable Oracle inventory/configuration used by the discovery logic.
- **`tail-all` fails immediately:** test strict, passwordless SSH using the exact
  names returned by `exatb nodes`; pre-populate `known_hosts` rather than
  disabling checking.
- **SQL shortcut is not found or is the wrong script:** inspect `SQLPATH`, source
  the activation again, and check for a same-named `.sql` file in the current
  directory or user SQL directory.
- **SQLcl, OraTop, ADRCI, DGMGRL, or OPatch is missing:** the related command
  reports the expected executable. Select the correct CDB env/Oracle home, then
  rerun `exatb doctor`.

Run the dependency-free fixture suite with `bash tests/run.sh` or `make test`.
When the default `bash` is older than 4.2, use `make test
BASH=/absolute/path/to/bash`. See
[`docs/exadata-integration-checklist.md`](docs/exadata-integration-checklist.md)
for checks that require real Oracle and Exadata VMs.
