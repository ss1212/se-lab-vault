# Vault, Secret and Postgres Data Source Lab

## What you demo

A company keeps its database password in its own vault. It does not want the cloud to hold it.
Beacon can still collect metadata from that database.

In this lab you prove it:

- The password lives only in **HashiCorp Vault** on your laptop.
- Beacon stores only a **reference**: which vault, which path, which key.
- Your **remote executor** (on your laptop) reads the password from Vault, connects to Postgres, and sends only the table list to Beacon.
- You see the tables in the Beacon catalog. The password and the Vault token never left your laptop.

If your class also has an Okta sign-in lab, do this lab first. Okta sign-in changes how you sign in to the tenant.

## How it works end to end

### The pieces

```mermaid
flowchart LR
  subgraph L["YOUR LAPTOP (Docker)"]
    V["lab-vault<br/>HashiCorp Vault<br/>holds the DB password"]
    P["lab-postgres<br/>database labdb<br/>user lab_reader"]
    X["Remote executor<br/>reads Vault, then reads Postgres"]
    F["vault-auth.json<br/>read-only Vault token<br/>stays on the laptop"]
    F -.-> X
    X -->|"reads the password"| V
    X -->|"connects as lab_reader"| P
  end
  subgraph B["YOUR TENANT (BMC)"]
    A["Admin UI<br/>Secret Vault<br/>where your Vault is"]
    D["Beacon Data Sources<br/>secret reference<br/>and data source"]
    C["Catalog<br/>tables from Postgres"]
  end
  X <-->|"HTTPS, outbound only<br/>polls for tasks, sends results"| D
  A --- D
  D --> C
```

### Step by step

```mermaid
sequenceDiagram
  autonumber
  actor S as You
  participant AU as Admin UI
  participant B as Beacon (BMC)
  participant E as Executor (laptop)
  participant V as Vault (laptop)
  participant P as Postgres (laptop)
  S->>AU: Register the vault (URL and mount path)
  AU-->>S: Vault ID
  S->>E: Put Vault ID and token in vault-auth.json, restart the executor
  S->>B: Register the secret LAB_DB_PASSWORD (vault, path, key). No value is stored
  S->>B: Create the data source. The password field is the placeholder LAB_DB_PASSWORD
  S->>B: Run the data source
  E->>B: Poll for tasks (outbound HTTPS)
  B-->>E: Task with the placeholder
  E->>B: Ask where the secret lives (vault location, path, key)
  E->>V: Read lab/ID/db with your read-only token
  V-->>E: The password
  E->>P: Connect as lab_reader
  P-->>E: Table list
  E->>B: Send the metadata only
  B-->>S: Tables in the catalog
```

### Who holds what

| Item | Where it lives | Does BMC see it? |
|---|---|---|
| Database password | In Vault, on your laptop | **No** |
| Read-only Vault token | `agent-data/vault-auth.json`, on your laptop | **No** |
| Where Vault is (URL, mount path) | Admin UI, **Secret Vault** | Yes. A reference. BMC never connects to your Vault |
| Secret reference (vault, path, key) | Beacon, **Secrets** tab | Yes. A reference. It has no value |
| Table and column names | Beacon catalog | Yes. This is the result you want |

### What proves it works

- The run **Succeeds** and `customers`, `orders` and `products` appear in the catalog.
- You change the password in Vault and run again. The run **fails** with `password authentication failed`. So the password really came from Vault.

## Detailed instructions

Everything below is the step-by-step guide. The part table shows the order.

## How to read this guide

- Read it once from top to bottom. Then do the steps in order.
- Replace anything in `< >` with your own value. `<id>` is your student id, like `s07`.
- **Bold** words are buttons, tabs and fields on the screen.
- Step names: **P** is before class, **E** is the executor, **S** is the secret and data source.
- Each step ends with **You see** or **Check**. If you do not see it, stop and read Troubleshooting.
- Two apps are involved. The name at the top left (**Admin** or **Beacon**) is a switcher. Click it to move between them.

### The parts

| Part | When | You do | You see at the end |
|---|---|---|---|
| P1 to P3 (about 30 min) | Before class | Check laptop, start Vault and Postgres in Docker, store your secret | Vault holds your secret |
| E1 to E11 | Class, part 1 | Sign in, download and start the executor, add the connector | Executor is Healthy. PostgreSQL is Installed |
| S1 to S7 | Class, part 2 | Register vault and secret, run the Postgres ingest | Tables in the catalog |
| Clean up | End | Remove everything | Nothing left running |

## Your handout

| Item | Your value | You get it |
|---|---|---|
| Student id (example `s07`). Use it in every name | | Before class |
| Tenant URL | | Before class |
| Admin sign-in (email and how to sign in) | | Before class |
| Tenant id | | Before class |
| Cloud endpoint | | Before class |
| Executor package folder (holds `agent-data` and `agent.env`) | | Before class |

Keep tokens and passwords private. Do not paste them in chat.

## What you need on your laptop

Vault and Postgres both run in Docker. You install nothing else.

| System | You need |
|---|---|
| Windows 10 or 11 | **WSL 2** with Ubuntu, and **Docker Desktop** with WSL integration turned on for Ubuntu |
| macOS | Docker Desktop (or Rancher Desktop) |
| Linux | Docker Engine with the Compose plugin |

**Windows: every command in this guide runs in the Ubuntu (WSL) terminal.** Do not use PowerShell, cmd or Git Bash.

One-time Windows setup. Skip it if `wsl -l -v` already shows Ubuntu, version 2:

1. Open PowerShell as administrator. Run `wsl --install -d Ubuntu`. Restart when asked. Open **Ubuntu** from the Start menu. Make a user name and password.
2. Install Docker Desktop. Open **Settings > Resources > WSL integration**. Turn on **Ubuntu**. Click **Apply & restart**.
3. In the Ubuntu terminal, run `docker version`. It must print a Client and a Server section.

Keep this repo and the executor package in your Ubuntu home folder (`~`). Do not run them from `/mnt/c/...`. That is your Windows drive. It is slow and breaks file permissions.
A folder you cloned or unzipped with Windows tools is there. Copy it over:

```bash
cp -r /mnt/c/Users/<your Windows name>/<path to the repo folder> ~/
cd ~/<repo folder>/lab
chmod +x *.sh initdb/*.sh
sed -i 's/\r$//' *.sh initdb/*.sh
```

Check where you are: `pwd` must start with `/home/`, not `/mnt/`.

## Before class (P1 to P3)

Do P1 to P3 the day before. They take about 30 minutes. You download and install the executor in class (Steps E2 to E10).

### P1. Check your laptop

Open a terminal (Windows: Ubuntu). Get this repo into your home folder. Go to its `lab` folder.

```bash
cd ~
git clone <repo url>
cd <repo folder>/lab
chmod +x *.sh initdb/*.sh
./preflight.sh <cloud endpoint from your handout>
```

No `git`? On GitHub click **Code**, **Download ZIP**. Windows: your downloads are under `/mnt/c/Users/<your Windows name>/Downloads`. Copy the zip to `~` and unzip it there. The repo is private. Ask your facilitator for access.

If any error says `bad interpreter` or shows `\r`, the files have Windows line endings. Fix once: `sed -i 's/\r$//' *.sh initdb/*.sh`. Then run the command again.

Stay in this `lab` folder for P3 and for Step 3.x. Use it as your "lab terminal".

| You see | Meaning | Do |
|---|---|---|
| All PASS | Ready | Go to P2 |
| FAIL on Docker | Docker is not running, or WSL integration is off | Start Docker Desktop. Windows: turn on WSL integration (see above) |
| FAIL on disk or memory | Not enough room | Free space. Give Docker 4 GB |
| FAIL on port 5432 or 8200 | Another program uses the port. Often a Postgres or Vault you started earlier | Stop it, or ask your facilitator |
| FAIL on a `/mnt/...` folder | The repo is on the Windows drive | Run the `cp -r ...` command that `preflight.sh` prints. Then `cd` into the copy and run `./preflight.sh` again |
| FAIL on controller | Your network blocks BMC | Note the proxy flags it prints. You use them in Step E8 |
| `INFO  architecture arm64 ... runs under emulation` | Apple chip. The executor runs slower | Normal. Allow more time. This line is not a failure |

### P2. Start Vault and Postgres

One command starts both in Docker. Dev mode is for learning only. Vault keeps its data in memory and has no TLS.

```bash
./up.sh <id>
```

You see this block. Copy it to a text file.

```
Postgres host:port           host.docker.internal:5432
Postgres database / user     labdb / lab_reader
Postgres password            <random>
```

| Check | Pass |
|---|---|
| Last lines say `Postgres and Vault are ready.` | Yes |
| `docker ps --filter name=lab` | Two containers: `lab-postgres` and `lab-vault`, both `healthy` |

The script makes a random Vault root token. It keeps it in `lab/.lab-state`. You never type it. Never give it to the executor.

### P3. Put your secret in Vault and make a read-only token

```bash
./vault-setup.sh <id>
```

It writes the secret, loads a read-only policy, makes a read-only token, and tests that the token cannot read other paths. You see this block. Copy it to your text file.

```
Vault URL (Admin UI form)       http://host.docker.internal:8200
Vault token (read only)         hvs.
Secret path                     lab/<id>/db
Key                             password
```

This token is your **Vault token**. It can read only `lab/<id>/*`.

Dev Vault forgets everything when its container stops or Docker restarts. If that happens, run `./up.sh <id>` and `./vault-setup.sh <id>` again. The token changes, so update `vault-auth.json` (Step S3).

## Part E. The executor

### Step E1. Sign in as admin

1. Open your tenant URL.
2. Sign in with the admin details from your handout.
3. If you land in **Beacon**, click the name at the top left and choose **Admin**.

| You see | Pass |
|---|---|
| The Admin UI. Left menu lists Users, Groups, Roles, Connections, Manage SSO, Secret Vault, Policy Set | Yes |

### Step E2. Start the executor download

The executor package is large. Start the download now. Go on to Step E3 while it downloads.

1. Switch to **Beacon**. Left menu: **Admin → Remote Executors**.
2. Click **Download Agent**.
3. In **Executor core version**, pick the one that ends with **(Latest)**. Only the current and previous release are offered.
4. Click **Download**. The button shows "Preparing download…". Then your browser starts the download.

You get one file: `beacon-remote-agent-split-<version>.tar.gz`. If a `.sha256` file also downloads, keep it in the same folder. Plan 10 to 20 minutes for the download. Check your browser's download list to see progress.

### Step E3. Look around

Switch back to **Admin**. Click each item once. Read the table. Write what each page does in your own words.

| Page | What it does |
|---|---|
| Users, Groups, Roles | People, their groups, their roles |
| Connections | Saved connections to other systems |
| Manage SSO | Connect the customer's company login. This is the Okta lab, not this one |
| Secret Vault | Register where secrets live. Part 3 |
| Policy Set | Access policies |

### Step E4. Create a second user

1. Left menu **Users**. Click **New User**.
2. Fill **First name**, **Last name**, **Email**. Use a mailbox you can read. Leave **Role** and **User group** empty.
3. Click **Create User**.

| You see | Pass |
|---|---|
| Toast "User created successfully", and the user in the list | Yes |
| An invite email arrives. The user sets a password from that link | Yes |

There is no password box. BMC always sends an invite.

### Step E5. Load the executor package

When the download has finished:

Windows: your browser saved the file in `C:\Users\<your Windows name>\Downloads`. In Ubuntu that is `/mnt/c/Users/<your Windows name>/Downloads`. Copy it to your home folder first.

```bash
cd ~
cp /mnt/c/Users/<your Windows name>/Downloads/beacon-remote-agent-split-<version>.tar.gz .   # Windows only
tar xzf beacon-remote-agent-split-<version>.tar.gz
cd beacon-remote-agent-split-<version>
chmod +x install.sh run.sh
./install.sh
```

`install.sh` checks each image file and loads five images into Docker. It takes a few minutes.

If you also got a `.sha256` file, check the download first, from the folder that holds both:
`shasum -a 256 -c beacon-remote-agent-split-<version>.tar.gz.sha256` (Linux: `sha256sum -c ...`). The line must end with `OK`.

| Check | Pass |
|---|---|
| `./install.sh` | Finishes with no error. It lists the five image tags |

Do not run `./run.sh` yet. You need a token first.

### Step E6. Check your local services

Vault and Postgres must be running. You started them in P2 and P3. Run these in any folder.

```bash
docker ps --filter name=lab
docker exec -e VAULT_ADDR=http://127.0.0.1:8200 -e VAULT_TOKEN=<Vault token from P3> lab-vault vault kv get secret/lab/<id>/db
docker run --rm curlimages/curl -s http://host.docker.internal:8200/v1/sys/health   # the first run downloads a small image
```

| Check | Pass |
|---|---|
| `docker ps` | `lab-postgres` and `lab-vault` are up |
| `vault kv get` | Shows keys `username` and `password`. This also proves your read-only token works |
| The last command | Prints JSON that contains `"sealed":false` |

The last command runs inside a container. It proves containers can reach Vault. If any check fails, redo P2 and P3.

### Step E7. Create the executor token

1. In **Beacon**, left menu **Admin → Remote Executors**.
2. Click **Create Token**.
3. In the dialog, type your **Agent ID**: `lab-<id>` (example `lab-s07`). This is your Executor ID. Beacon uses both names for the same value.
4. Click **Create Token**. Click **Copy token**.

| Important | |
|---|---|
| The token shows once. The page says "It will only be shown once" | Copy it now |
| The token works one time and expires soon | Use it in the next step right away. If it fails, make a new one with **Create another** |
| It belongs to this Agent ID | Use the same ID as `--agent-id` in Step E8 |

### Step E8. Start the executor

In the package folder from Step E5:

```bash
./run.sh \
  --agent-id    lab-<id> \
  --agent-name  "Lab <id>" \
  --tenant-id   <tenant id from handout> \
  --cloud-endpoint <cloud endpoint from handout> \
  --bootstrap-token "<token from Step E7>"
```

The cloud endpoint is your tenant URL plus `/beacon/agent-controller`. Example for `se7`:

```
--cloud-endpoint https://se7.platform.bmc.com/beacon/agent-controller
```

On the first start these four are required: `--agent-id`, `--tenant-id`, `--cloud-endpoint` and `--bootstrap-token`. `--agent-name` is the display name. Use it too. Do not leave out `--cloud-endpoint`.

Behind a proxy, add `--https-proxy <url>` and `--ca-bundle <file>`. Preflight printed the values to use. Ask your facilitator if it did not.

After the first start the token is used up. Later runs use the same flags without `--bootstrap-token`. Do not pass `--bootstrap-token` again. It makes the executor register again.

### Step E9. Check the executor is Healthy

1. Beacon → Admin → **Remote Executors**.
2. Find the card **lab-<id>**.

| You see | Meaning |
|---|---|
| Pending first poll | Waiting for the first contact. Wait up to 5 minutes. Apple chips are slower |
| Healthy | Good. Go on |
| Needs attention | Open the card. See Troubleshooting |
| Stays Pending first poll | See Troubleshooting |

### Step E10. Add the PostgreSQL connector

A new executor has no connectors. It cannot run a data source until you add one. The first install downloads a large file and builds a Python environment. **It takes several minutes.**

1. Click the **lab-<id>** card to open it.
2. Find the **Connectors** table. It has the columns Name, Installed, Latest available, State, Last run, Memory.
3. Click **Deploy Connector** (top right of that table).
4. In the dialog **Deploy Connector**:
   - **Connector**: choose **PostgreSQL**.
   - **Version**: leave the first one. It ends with **(Latest)**.
5. Click **Deploy**. The dialog closes. The connector appears in the table.
6. Wait until the **State** column says **Installed**. It says **Installing** first. Do not go on while it says Installing.

There is no "Remote Executor" box in the dialog. It installs on the executor whose page you opened. Check the breadcrumb at the top: `Remote Executors / <your executor name>`.

| You see | Pass |
|---|---|
| **PostgreSQL** in the table, State **Installing**, then **Installed** (about 5 minutes or more) | Yes |
| State stays **Installing** for over 15 minutes | No. Check the executor is Healthy. Then tell your facilitator |

### Step E11. Check the executor

| Check | Pass |
|---|---|
| Second user is in the Users list | |
| Card `lab-<id>` is Healthy | |
| **PostgreSQL** shows **Installed** in the Connectors table | |

## Part S. Vault, secret and data source

### Step S1. Register the vault

1. Admin UI → **Secret Vault** → **New Vault**.
2. **Name**: `lab-vault-<id>`.
3. **Type**: **HashiCorp Vault**.
4. You see an alert, "BMC will not connect to this vault". There is no test button. That is correct.
5. Under **Vault location**:

| Field | Value |
|---|---|
| Vault URL | `http://host.docker.internal:8200` |
| Mount path | `secret` |
| Namespace | leave empty |
| CA certificate path | leave empty |

6. Click **Add Vault**.

**Fill in Vault URL.** The form does not stop you if it is empty, but nothing will work.

### Step S2. Copy the Vault ID

A dialog says "lab-vault-<id> is registered".

1. Click **Copy** next to **Vault ID**. Paste it into your text file.
2. Click **Done**.

You can copy the ID again later from the Vault ID column on the Secret Vault page.

### Step S3. Tell the executor how to sign in to Vault

BMC never sees your Vault token. The executor reads it from a file on your laptop.

Do this in the executor package folder (the one with `run.sh`). Replace the two `< >` values first.

```bash
cd ~/beacon-remote-agent-split-<version>
cat > agent-data/vault-auth.json <<'EOF'
{
  "<Vault ID from Step S2>": { "mode": "token", "token": "<Vault token from P3>" }
}
EOF
echo "AGENT_SECRET_VAULT_AUTH_FILE=/app/data/vault-auth.json" >> agent.env
```

The second command tells the executor where the file is. `./run.sh` keeps lines you add to `agent.env`. Add that line **once**. If you come back to this step later to change the token, change only `vault-auth.json`. Do not add the line again.

The executor reads `vault-auth.json` only when it starts. If you change the file later, run `./run.sh` again.

Now run `./run.sh` again with the same flags as Step E8, without `--bootstrap-token`. Wait until the card **lab-<id>** is Healthy again.

| Check | Pass |
|---|---|
| `ls agent-data/vault-auth.json` finds the file | |
| The key is the Vault ID, not the vault name | |
| `grep AGENT_SECRET_VAULT_AUTH_FILE agent.env` shows one line | |
| Executor is Healthy | |

### Step S4. Register the secret

1. Beacon → **Data Sources** → **Secrets** tab → **Register secret**.
2. Fill the form:

| Field | Value |
|---|---|
| Vault | `lab-vault-<id>` |
| Name | `LAB_DB_PASSWORD` |
| Secret path | The path from P3, like `lab/<id>/db` |
| Key | `password` |

3. **Test resolve** is grey. That is correct. BMC cannot read your vault. Only your executor can.
4. Click **Register**.

Name rule: start with a letter. Use letters, digits and `_` only. Maximum 50 characters. `LAB_DB_PASSWORD` fits.

| You see | Pass |
|---|---|
| `LAB_DB_PASSWORD` in the Secrets list | Yes |

**What is stored where**

| Value | Stored in |
|---|---|
| Vault URL and mount | BMC (Secret Manager) |
| Secret name, vault, path, key | BMC. A reference only |
| Vault token | `agent-data/vault-auth.json` on your laptop |
| The password | Your Vault, read by your executor |

### Step S5. Create the data source

Beacon → **Data Sources** → **Sources** tab → **Create source**.

1. **Choose Data Source**: click the **Postgres** card. (The executor's connector list calls the same thing **PostgreSQL**. They are the same.)
2. **Configure Connection**, **Form** view:

| Field | Value |
|---|---|
| Host and Port | `host.docker.internal:5432` |
| Username | `lab_reader` |
| Password | Pick `LAB_DB_PASSWORD` from the list |
| Database | `labdb` |

3. Click **YAML** to check. The password line must read `password: "${LAB_DB_PASSWORD}"`. Click **Next**.
4. **Sync Schedule**: turn **Run on a schedule** off. Click **Next**.
5. **Finish up**:
   - **Name**: `lab-pg-<id>`.
   - Open **Advanced**. Set **Executor ID** to `lab-<id>`.
   - Click **Save & Run**.

**Do not skip the Executor ID.** If you leave `default`, the run goes to the BMC executor, which cannot reach your laptop or your vault.

### Step S6. Watch the run

1. Data Sources → **Run History** tab.
2. Open your run.

| You see | Meaning |
|---|---|
| Running | Wait. The first run can take several minutes on an Apple chip |
| Succeeded | Go on |
| Failed | Open the log. See Troubleshooting |

### Step S7. Find the tables in the catalog

1. Beacon → **Catalog**.
2. Search `customers`. Filter platform **Postgres**.
3. Open it.

| You see | Pass |
|---|---|
| Tables `customers`, `orders`, `products` from `labdb` | Yes |

## Final check

You are done when all four are true. Show them to your facilitator.

| # | Evidence | Where |
|---|---|---|
| 1 | `lab-<id>` is Healthy and PostgreSQL is Installed | Beacon → Admin → Remote Executors |
| 2 | `lab-vault-<id>` is listed | Admin UI → Secret Vault |
| 3 | `LAB_DB_PASSWORD` is listed | Beacon → Data Sources → Secrets |
| 4 | Searching `customers` finds the Postgres table | Beacon → Catalog |

## Extra (if you finish early)

| Try | You learn |
|---|---|
| Put a secret with no `password` key: `docker exec -e VAULT_ADDR=http://127.0.0.1:8200 -e VAULT_TOKEN=<root token from lab/.lab-state> lab-vault vault kv put secret/lab/<id>/db username=lab_reader pass=x`. Re-run the source | The run fails. BMC only checks the reference. The executor finds the problem when it reads. Restore with `./vault-setup.sh <id>` |
| Rotate: run the same `docker exec ... vault kv put` with `password=<new>`. Change the Postgres password to match. Re-run | Rotation happens in the vault. BMC needs no change. `kv put` replaces all keys, so send both |
| With your read-only token, read a path that is not yours: `docker exec -e VAULT_ADDR=http://127.0.0.1:8200 -e VAULT_TOKEN=<your read-only token> lab-vault vault kv get secret/lab/other/db` | Permission denied. That is least privilege |

## Troubleshooting

| You see | Likely cause | Do |
|---|---|---|
| Executor stays **Pending first poll** | The token was already used or has expired, `--agent-id` differs from the Agent ID you typed in Step E7, or a proxy | Make a new token. Match the IDs. Add proxy flags |
| Step E6 container check fails | `lab-vault` is not running, or the container cannot resolve `host.docker.internal` (some Linux setups) | Run `docker ps -a --filter name=lab`, then `./up.sh <id>` again. On Linux, tell your facilitator |
| Run stays queued, or the log shows `pod=beacon-actions`, or **Succeeded** with no tables | Executor ID is `default`. That runs on BMC's side, which cannot see your laptop | Edit the source. Open **Advanced**. Set **Executor ID** to `lab-<id>`. Run again |
| Run fails at once: `No version pin for connector 'postgres'` | The PostgreSQL connector is not installed on your executor | Do Step E10. Wait for **Installed**. Run again |
| Log: `Secret resolution failed` and nothing after it | The executor has no sign-in for this Vault ID: `vault-auth.json` is missing, the Vault ID in it is wrong, or the `AGENT_SECRET_VAULT_AUTH_FILE` line is not in `agent.env` | Recheck Step S3 and S2. Run `./run.sh` again |
| Log: `Secret resolution failed: "secret has no key 'password'"` | The Vault secret has no `password` key, or the **Key** in Step S4 is wrong | Run `./vault-setup.sh <id>`. Check **Key** is `password` |
| Run fails to connect to Postgres | `localhost` used, or Postgres is not up | Use `host.docker.internal:5432`. Run `./up.sh <id>` again |
| Log: `Secret resolution failed: Vault authentication failed: vault rejected the token or its policy` | Vault was restarted and lost its data and tokens. Or the token in `vault-auth.json` is old | Run `./up.sh <id>` and `./vault-setup.sh <id>`. Put the new token in `vault-auth.json`. **Run `./run.sh` again.** The executor reads `vault-auth.json` only when it starts. Editing the file is not enough |
| Log: `password authentication failed for user "lab_reader"` | Vault found the secret, but its password is not the Postgres password | Run `./vault-setup.sh <id>`. It writes the Postgres password into Vault again |
| **Register** is grey | A field is empty, or the name breaks the rule | Fix the field |
| **Add Vault** is grey | Name or Type is empty | Fill both |
| No invite email | Mail did not arrive | Tell your facilitator |

## Clean up

| Step | Do |
|---|---|
| 1 | Beacon → Data Sources: delete `lab-pg-<id>` |
| 2 | Secrets tab: delete `LAB_DB_PASSWORD` |
| 3 | Admin UI → Secret Vault: delete `lab-vault-<id>` |
| 4 | In the executor package folder: `docker compose -f docker-compose.split.yaml --profile discovery --profile evidence down`. Then run `docker ps`. No `beacon`, `executor`, `discovery` or `evidence` container should be left |
| 5 | In `lab/`: `./down.sh` (removes the Vault and Postgres containers) |
| 6 | Delete the executor package folder, `vault-auth.json`, and your text file with tokens |
