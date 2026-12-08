Author: Kyzer Fox

# Sky Cowboy – Backcountry Aviation Weather

A small web app for pilots. Type in one or more airport codes (like `KLXV, KJAC`) and it pulls live weather reports from [aviationweather.gov](https://aviationweather.gov), translates them into plain units (°F, MPH, inHg), shows the FAA flight category (VFR / MVFR / IFR / LIFR), flags stale reports, and reads you the briefing in a western drawl.

Built with **Python + Flask** and plain HTML/CSS/JS. The same app can be deployed with **Terraform** to **Azure**, **Google Cloud**, or **AWS**.

| Endpoint | What it returns |
|---|---|
| `GET /` | The web page |
| `GET /api/metar?ids=KLXV,KJAC` | Current weather (METAR) for each airport |
| `GET /api/taf?ids=KLXV` | Forecast (TAF) for each airport |

## Repository layout

```text
app/                 The Flask app (app.py, weather.py, static/, tests/)
  Dockerfile         Container image, used by Google Cloud Run
  Procfile           Start command, used by AWS Elastic Beanstalk
terraform/
  azure/             Azure App Service
  gcp/               Google Cloud Run
  aws/               AWS Elastic Beanstalk
app_test/            Sample Node app from the class guide (not deployed)
```

## Run it locally

```bash
cd app
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
pytest -q tests/
python3 app.py            # then open http://localhost:8080
```

## Deploy with Terraform

Install [Terraform](https://developer.hashicorp.com/terraform/install) and the CLI for the cloud you pick. Each cloud has its own folder, and every folder works the same way:

```bash
cd terraform/<azure|gcp|aws>
terraform init
terraform workspace select -or-create dev
terraform apply -var-file=environments/dev.tfvars
```

`dev.tfvars` uses the cheapest/free settings; `prod.tfvars` uses a slightly larger size. The workspace name must match the tfvars file (Terraform stops with an error if it doesn't).

| Cloud | Service | How the code gets there |
|---|---|---|
| Azure | App Service (F1 free plan) | Zip upload with `az webapp deploy` |
| GCP | Cloud Run (scales to zero) | Docker image built with Cloud Build |
| AWS | Elastic Beanstalk (one `t3.micro`) | Terraform zips and uploads it for you |

### Azure – App Service

You need [Terraform](https://developer.hashicorp.com/terraform/install) and the [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli). Run everything from the repo root unless a step says otherwise. Commands are shown for **Mac/Linux (bash)** and **Windows (PowerShell)**.

**1. Sign in**

```bash
az login
```

**2. Pick a subscription (only if you have more than one)**

See which subscription is active (`IsDefault` = `True`), and switch if it's the wrong one:

```bash
az account list --output table
az account set --subscription "<subscription name or id>"
```

Then tell Terraform which subscription to use:

```bash
# Mac/Linux
export ARM_SUBSCRIPTION_ID=$(az account show --query id --output tsv)
```

```powershell
# Windows
$env:ARM_SUBSCRIPTION_ID = az account show --query id --output tsv
```

This only lasts for the current terminal window; set it again if you open a new one.

**3. Create the infrastructure**

```bash
cd terraform/azure
terraform init
terraform workspace select -or-create dev
terraform apply -var-file=environments/dev.tfvars
```

Type `yes` when asked. If it fails with `RequestDisallowedByAzure`, your subscription doesn't allow the region: change `location` in `terraform/azure/environments/dev.tfvars` (e.g. `eastus`, `westus2`) and run `apply` again.

**4. Zip the app**

The app's files must be at the **top level** of the zip, not inside an `app/` folder. Still in `terraform/azure`:

```bash
# Mac/Linux
(cd ../../app && rm -f ../app.zip && zip -r ../app.zip . -x '*__pycache__*' '.pytest_cache/*' '.venv/*' 'tests/*')
```

```powershell
# Windows
Remove-Item ..\..\app.zip -ErrorAction SilentlyContinue
tar -a -c -f ..\..\app.zip --exclude=.venv --exclude=__pycache__ --exclude=.pytest_cache -C ..\..\app .
```

(`tar` is built into Windows 10 and 11. It's used instead of `Compress-Archive`, because older PowerShell versions write zip paths with backslashes, which Azure's Linux servers can't read.)

On Windows you can also do it by hand: open the `app` folder, select **everything inside it** (not the folder itself), right-click → **Send to → Compressed (zipped) folder**, and save it as `app.zip` in the repo root.

**5. Upload the app and open it**

```bash
# Mac/Linux
az webapp deploy --resource-group "$(terraform output -raw resource_group_name)" \
  --name "$(terraform output -raw web_app_name)" --src-path ../../app.zip --type zip
terraform output web_app_url
```

```powershell
# Windows
az webapp deploy --resource-group (terraform output -raw resource_group_name) `
  --name (terraform output -raw web_app_name) --src-path ..\..\app.zip --type zip
terraform output web_app_url
```

Open the URL it prints. The free plan sleeps when idle, so the first load can take 30+ seconds, and the first start after a deploy can take a couple of minutes. If `az webapp deploy` says `Site failed to start within 10 mins`, open the URL anyway; it's often already running. Don't add `--clean true` to the deploy command; it skips installing `requirements.txt`.

## Tear down

From the same cloud folder and workspace (on Azure, make sure `ARM_SUBSCRIPTION_ID` is still set):

```bash
terraform destroy -var-file=environments/dev.tfvars
```

## Good to know

- **State is local.** Terraform remembers what it built in `terraform.tfstate.d/` on the machine that ran `apply` (not committed to Git). Run `destroy` from that same machine.
- **No secrets in Git.** Subscription/project IDs and cloud credentials come from your CLI login or environment variables, never from these files.
- **Azure shows its default welcome page?** The web app is on the wrong runtime. Run `terraform apply` again so `python_version = "3.12"` is set.
- **Region not allowed?** Change `location` / `region` in `environments/dev.tfvars`.
