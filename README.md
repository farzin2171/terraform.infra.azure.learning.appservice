# Azure App Service: Deployment Slots & Blue/Green Swap with Terraform

A hands-on sample that uses **Terraform** to build an Azure App Service with a
**staging deployment slot**, plus two tiny **.NET 8** apps (one **blue**, one
**green**) that you deploy to the two slots and **swap** with zero downtime.

Inspired by [Terraform-Full-Course-Azure, day 17](https://github.com/piyushsachdeva/Terraform-Full-Course-Azure/blob/main/lessons/day17/main.tf),
updated to the current `azurerm` resources (the `azurerm_app_service*`
resources used in older samples were removed in provider 4.0).

---

## Table of contents

1. [Concepts](#1-concepts)
2. [What gets created](#2-what-gets-created)
3. [Repository layout](#3-repository-layout)
4. [Prerequisites](#4-prerequisites)
5. [Step-by-step walkthrough](#5-step-by-step-walkthrough)
6. [Swap with preview](#6-swap-with-preview-optional)
7. [Rollback](#7-rollback)
8. [How the sample works (design notes)](#8-how-the-sample-works-design-notes)
9. [Terraform reference](#9-terraform-reference)
10. [Script reference](#10-script-reference)
11. [Running the apps locally](#11-running-the-apps-locally)
12. [Cost & cleanup](#12-cost--cleanup)
13. [Troubleshooting](#13-troubleshooting)
14. [Going further](#14-going-further)

---

## 1. Concepts

**Deployment slot**: a live, separately addressable instance of your web app
(its own hostname, e.g. `myapp-staging.azurewebsites.net`) that runs on the
*same App Service plan* as production. You deploy and test there first.

**Swap**: App Service exchanges the content and configuration of two slots. It
first **warms up** the source slot, then switches the routing. Users never hit
a cold or half-deployed app, and the previous production version stays in the
other slot, so **rollback is just another swap**.

**Blue/green deployment**: you keep two versions side by side. One is live
("blue"), the next is prepared and validated ("green"). When green is ready you
flip traffic to it. Slots are the App Service implementation of that pattern.

```
        Before swap                              After swap
┌───────────────────────────┐           ┌───────────────────────────┐
│ production slot  → BLUE   │           │ production slot  → GREEN  │
│ (serves customers)        │   swap    │ (serves customers)        │
├───────────────────────────┤  ──────►  ├───────────────────────────┤
│ staging slot     → GREEN  │           │ staging slot     → BLUE   │
│ (being validated)         │           │ (instant rollback target) │
└───────────────────────────┘           └───────────────────────────┘
```

## 2. What gets created

| Resource | Terraform type | Notes |
|---|---|---|
| Random suffix | `random_string` | Web app names are globally unique |
| Resource group | `azurerm_resource_group` | `<prefix>-rg` |
| App Service plan | `azurerm_service_plan` | Linux, **S1** (slots need Standard or higher) |
| Web app (= production slot) | `azurerm_linux_web_app` | .NET 8, HTTPS only, health check `/health` |
| Staging slot | `azurerm_linux_web_app_slot` | Same plan, same runtime |

Terraform only creates infrastructure. **Application code is deployed and
swapped by the scripts**, because deployments and swaps are runtime operations,
not desired-state infrastructure. (There is no Terraform resource that performs
a swap.)

## 3. Repository layout

```
.
├── provider.tf        # azurerm + random provider, version pins
├── variables.tf       # prefix, location, sku, .NET version, slot name, tags
├── main.tf            # resource group, plan, web app, staging slot
├── outputs.tf         # names and URLs consumed by the scripts
├── apps/
│   ├── blue/          # BlueApp   - v1.0.0, blue page   (initially → production)
│   └── green/         # GreenApp  - v2.0.0, green page  (initially → staging)
└── scripts/
    ├── deploy.ps1     # publish + zip-deploy blue or green to a slot
    ├── swap.ps1       # swap / preview / complete / cancel
    └── status.ps1     # show what each slot is serving
```

## 4. Prerequisites

| Tool | Version used | Check |
|---|---|---|
| Terraform | >= 1.9 | `terraform version` |
| Azure CLI | recent | `az version` |
| .NET SDK | 8.0+ (built with 10.0 SDK targeting `net8.0`) | `dotnet --list-sdks` |
| PowerShell | 7+ (or Windows PowerShell 5.1) | `$PSVersionTable` |
| Azure subscription | permission to create resources | `az account show` |

Log in and select your subscription:

```powershell
az login
az account set --subscription "<subscription-id-or-name>"

# Terraform's azurerm provider reads the subscription from this variable
$env:ARM_SUBSCRIPTION_ID = (az account show --query id -o tsv)
```

> The azurerm provider (v4+) **requires** a subscription ID, set
> `ARM_SUBSCRIPTION_ID` as above or add `subscription_id` to the provider block.

## 5. Step-by-step walkthrough

All commands run from the repository root.

### Step 1: Create the infrastructure

```powershell
terraform init
terraform plan -out tfplan
terraform apply tfplan
```

Useful outputs:

```powershell
terraform output
# production_url = "https://serviceapp-abc12.azurewebsites.net"
# staging_url    = "https://serviceapp-abc12-staging.azurewebsites.net"
# web_app_name   = "serviceapp-abc12"
```

At this point both slots run the default placeholder site.

### Step 2: Deploy BLUE to production, GREEN to staging

```powershell
./scripts/deploy.ps1 -App blue  -Slot production
./scripts/deploy.ps1 -App green -Slot staging
```

Each call runs `dotnet publish`, zips the output into `artifacts/`, and uploads
it with `az webapp deploy`.

### Step 3: Verify the starting state

```powershell
./scripts/status.ps1
```

```
Slot       Color Version SlotName   Url
----       ----- ------- --------   ---
production blue  1.0.0   production https://serviceapp-abc12.azurewebsites.net
staging    green 2.0.0   staging    https://serviceapp-abc12-staging.azurewebsites.net
```

Open both URLs in a browser: the production page is blue, the staging page is
green. You can also use `curl <url>/api/info`.

### Step 4: Swap

```powershell
./scripts/swap.ps1
```

Equivalent raw command:

```powershell
az webapp deployment slot swap -g serviceapp-rg -n <web_app_name> `
   --slot staging --target-slot production
```

### Step 5: Verify the result

```powershell
./scripts/status.ps1
```

```
Slot       Color Version SlotName   Url
----       ----- ------- --------   ---
production green 2.0.0   production https://serviceapp-abc12.azurewebsites.net
staging    blue  1.0.0   staging    https://serviceapp-abc12-staging.azurewebsites.net
```

Notice two things:

* **Colour / version moved**: they are part of the *code*, which swaps.
* **`SlotName` did not move**: it is a *sticky* app setting that belongs to the
  slot, not the code. See [design notes](#8-how-the-sample-works-design-notes).

The same production URL now shows green. Refresh the page while the swap runs
to confirm there is no downtime.

## 6. Swap with preview (optional)

Swap with preview lets you test the new version **using production
configuration** before any traffic moves.

```powershell
./scripts/swap.ps1 -Preview     # phase 1: apply prod settings to staging, restart it
# browse the staging URL and validate...
./scripts/swap.ps1 -Complete    # phase 2: finish the swap
# or
./scripts/swap.ps1 -Cancel      # abandon, restore the original staging settings
```

## 7. Rollback

After a swap the previous production code is still in the staging slot.
Rolling back is the same operation:

```powershell
./scripts/swap.ps1
./scripts/status.ps1     # production is blue again
```

Keep the old version in the staging slot until you are confident in the new
release. Deploying something new to staging overwrites that rollback target.

## 8. How the sample works (design notes)

**Apps** (`apps/blue`, `apps/green`): ASP.NET Core minimal APIs.

| Endpoint | Purpose |
|---|---|
| `/` | Full-page colour (blue or green), version, slot name, host |
| `/api/info` | JSON: `color`, `version`, `slot`, `host`, `instance`, `startedUtc` |
| `/health` | Returns 200; used by App Service health check and swap warm-up |

`color` and `version` are compiled into each app, so they follow the code
through a swap. `slot` comes from the `SLOT_NAME` environment variable.

**Sticky (slot) settings.** By default, app settings travel with the content
during a swap. Settings that describe the *environment* (connection strings to
a prod database, `SLOT_NAME`, feature flags per environment) must not. In
Terraform:

```hcl
sticky_settings {
  app_setting_names = ["SLOT_NAME"]
}
```

This is declared on the web app and applies to the slot pair. That is why the
page says `slot: production` regardless of which colour is currently live.

**Warm-up.** `WEBSITE_SWAP_WARMUP_PING_PATH=/health` and
`WEBSITE_SWAP_WARMUP_PING_STATUSES=200` make App Service call `/health` on the
source slot after applying settings and only proceed once it returns 200. If it
never does, the swap is aborted and production is untouched.

**Health check.** `health_check_path = "/health"` also lets App Service
remove an unhealthy instance from the load-balancer rotation (only effective
with 2+ instances).

**Same plan = same VM.** Slots share the plan's compute. A heavy load test
against staging can slow production. For real isolation use a separate plan.

**`always_on = true`** keeps the app loaded so warm-up and health checks are
meaningful (supported on Basic and above).

## 9. Terraform reference

### Variables (`variables.tf`)

| Name | Default | Description |
|---|---|---|
| `prefix` | `serviceapp` | Prefix for resource names |
| `location` | `canadacentral` | Azure region |
| `sku_name` | `S1` | Plan SKU; validation blocks F1/D1/B1-B3 (no slot support) |
| `dotnet_version` | `8.0` | Runtime for both slots; match the apps' `TargetFramework` |
| `slot_name` | `staging` | Name of the non-prod slot |
| `tags` | learning tags | Tags on all resources |

Override with a `terraform.tfvars` (git-ignored in this repo) or `-var`:

```powershell
terraform apply -var="location=eastus2" -var="prefix=bgdemo"
```

### Outputs (`outputs.tf`)

`resource_group_name`, `web_app_name`, `slot_name`, `production_url`,
`staging_url`.

### Migrating from the old sample

| Old (removed in azurerm 4.0) | Current |
|---|---|
| `azurerm_app_service_plan` with `sku { tier, size }` | `azurerm_service_plan` with `os_type`, `sku_name` |
| `azurerm_app_service` | `azurerm_linux_web_app` / `azurerm_windows_web_app` |
| `azurerm_app_service_slot` (`app_service_name`, `app_service_plan_id`) | `azurerm_linux_web_app_slot` (`app_service_id`) |

## 10. Script reference

| Script | Parameters | What it does |
|---|---|---|
| `deploy.ps1` | `-App blue\|green` (required), `-Slot production\|staging` (default `staging`), `-ResourceGroup`, `-WebAppName` | `dotnet publish`, zip, `az webapp deploy` |
| `swap.ps1` | `-Preview`, `-Complete`, `-Cancel`, `-ResourceGroup`, `-WebAppName`, `-Slot` | `az webapp deployment slot swap` with the matching `--action` |
| `status.ps1` |: | Calls `/api/info` on both slots and prints a table |

Resource group and web app names default to `terraform output`, so no manual
copy/paste is needed.

## 11. Running the apps locally

```powershell
dotnet run --project apps/blue  --urls http://localhost:5001
dotnet run --project apps/green --urls http://localhost:5002
```

Locally `slot` shows `local` because `SLOT_NAME` isn't set.

## 12. Cost & cleanup

An **S1 Linux plan costs roughly US$70/month** (billed hourly while it exists,
whether or not it is used). Destroy it when you finish:

```powershell
terraform destroy
```

## 13. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `subscription ID could not be determined` | Set `$env:ARM_SUBSCRIPTION_ID` (see prerequisites) |
| `The name 'x' is already in use` | Web app names are global. Re-apply (new random suffix) or change `prefix` |
| Slot creation fails on Free/Basic | Slots need S1+ |
| `azurerm_app_service_plan` not found / unsupported | Old resource names; use the ones in this repo |
| Deploy succeeds but site shows the default page | Wait ~1 min for the app to start; check `az webapp log tail -g <rg> -n <app>` |
| `HTTP 500.30` / app fails to start | `dotnet_version` doesn't match the app's `TargetFramework` |
| Swap fails at warm-up | `/health` doesn't return 200 on the source slot; check the staging URL directly |
| `terraform output` fails in a script | Run `terraform apply` first, or pass `-ResourceGroup` and `-WebAppName` |
| Terraform wants to revert app settings after a swap | Expected if you change non-sticky settings outside Terraform; keep environment-specific settings sticky |

## 14. Going further

* **Traffic routing / canary**: send a percentage of production traffic to a
  slot with `az webapp traffic-routing set --distribution staging=10` before
  doing the full swap (`traffic-routing clear` removes it).
* **Auto swap**: configure *auto swap* on the staging slot so every deployment
  there swaps itself into production after warm-up.
* **CI/CD**: run `deploy.ps1` (staging) → smoke test `/api/info` → `swap.ps1`
  in an Azure DevOps or GitHub Actions pipeline.
* **Remote state**: store Terraform state in an Azure Storage backend instead
  of local files.
* **Secrets**: use Key Vault references in app settings; mark environment-specific
  ones as sticky.
