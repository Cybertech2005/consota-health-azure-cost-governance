# Lab 06: Follow the Money: A Cloud Cost Dashboard for a Fictional Healthcare Network (Terraform)

![Terraform checks](https://github.com/Cybertech2005/consota-health-azure-cost-governance/actions/workflows/terraform.yml/badge.svg)

Week 6 of my Azure portfolio. A fictional regional healthcare network moved to Azure and its cloud bill is climbing fast. The question: **who is spending what, and how do we find out before the invoice arrives?**

> **Scope note:** fictional scenario, built in a personal Azure subscription, all resources deleted afterward. Consota Health is a made-up organization. This is a cost governance exercise, not a production deployment, and it is not a claim of HIPAA compliance.

## Walkthrough
[Click here for walkthrough](ADD-LOOM-LINK-HERE)

## The story
Consota Health runs 3 hospitals and 12 clinics. Radiology, Cardiology and Billing all share one Azure subscription, and nobody tags anything. When finance asks *"why did the bill jump 40%?"*, IT has no answer.

Leadership wants three things:
1. **Know who owns what.** Every resource is labeled with a department, an environment and an owner.
2. **Get warned early.** Alerts fire mid-month, not when the invoice lands.
3. **Make it repeatable.** No clicking around the portal. Everything is built from code so it can be audited and rebuilt.

## Why this matters in healthcare
| Healthcare problem | What I built |
|---|---|
| **Departments share one bill.** Radiology, Cardiology and Billing all spend from the same subscription, so finance can't charge costs back | A `department` tag on every resource, plus a Workbook dashboard that shows which resource groups are tagged and which aren't |
| **Some resources hold patient data (PHI)** and need extra care | A `data-classification` tag (`phi` / `non-phi`) so security teams can spot PHI resources at a glance |
| **Overspending comes out of patient-care budgets** | A $200 monthly budget with alerts at 25%, 50% and 100%, so overspending is caught mid-month instead of at invoice time |
| **The organization gets audited** and has to show who changed what | Subscription activity logs flow into Log Analytics, and all infrastructure is defined in code with a Git history |
| **Alerts have to reach a human who can act** | An action group emails the team and triggers a Logic App that sends a readable alert with the budget name and amount spent |

## How it works
```
Budget ($200/mo) ──► Action Group ──┬──► Email (Azure alert)
                                    └──► Logic App ──► Gmail (formatted alert)

Subscription activity log ──► Diagnostic setting ──► Log Analytics workspace

Azure Resource Graph ──► Workbook (tag visibility dashboard)
```

## What Terraform builds
| Resource | Name | Purpose |
|---|---|---|
| Resource group | `rg-consota-costgov-dashboard-<name>` | Holds everything, tagged |
| Log Analytics workspace | `law-consota-<name>` | Stores the activity logs (30-day retention) |
| Action group | `ag-consota-alerts-<name>` | Who gets notified |
| Consumption budget | `budget-consota-<name>` | $200/month, alerts at 25/50/100% |
| Logic App | `la-consota-alert-<name>` | Formats and sends the alert email |
| Diagnostic setting | `diag-consota-sub-to-law` | Sends subscription logs to the workspace |

Built in the portal after deployment: the Logic App workflow (HTTP trigger + Gmail action), the Logic App receiver on the action group, and the Workbook.

**CI:** GitHub Actions runs `terraform fmt -check` and `terraform validate` on every push.

## Screenshots
| | |
|---|---|
| `terraform plan`: 6 to add | ![plan](docs/screenshots/01-terraform-plan.png) |
| `terraform apply`: complete | ![apply](docs/screenshots/02-terraform-apply.png) |
| Resource group with Consota tags | ![rg](docs/screenshots/03-resource-group-tags.png) |
| Logic App workflow | ![logic app](docs/screenshots/04-logic-app-designer.png) |
| Action group test: Logic App success | ![test](docs/screenshots/05-action-group-test.png) |
| Before: alert emails arrive, but the Logic App one is raw JSON | ![before](docs/screenshots/06-gmail-alerts.png) |
| Debugging: run history showed `alertRule` and `severity` are null | ![debug](docs/screenshots/07-run-history-debug.png) |
| After: readable alert email | ![after](docs/screenshots/08-email-after.png) |
| Workbook: only Consota is tagged | ![workbook](docs/screenshots/09-workbook-tags.png) |

## Challenges (and how I fixed them)
- **Subscription ID format error.** The budget resource on AzureRM v3 wanted `/subscriptions/<id>`, not just the ID. I fixed it with string interpolation in `main.tf`.
- **Capital letters in resource names.** `yourname = "Jaden"` produced mixed-case names. I switched to lowercase to follow Azure naming conventions.
- **The alert email was unreadable.** At first the email body was raw JSON. Then two fields came back blank. I opened the Logic App **run history**, read the raw payload, and found:
  1. The action group was sending the old alert format. Enabling the **common alert schema** fixed that.
  2. Budget alerts leave `alertRule` and `severity` as `null`. I switched to budget-specific fields (`BudgetName`, `SpentAmount`) instead.
- **Keeping secrets out of the repo.** The Logic App callback URL contains a signing key, so it stays out of screenshots, and `.gitignore` excludes `terraform.tfvars` and the state files.

## What I learned
- Terraform reads every `.tf` file in a folder as one configuration. Splitting it into `main`, `variables`, `outputs` and `tfvars` keeps it readable.
- Variables mean you write a value once and reuse it everywhere.
- Pinning the provider version (`~> 3.0`) keeps upgrades deliberate.
- When an integration returns blanks, read the actual payload instead of guessing.
- Tags are what turn one big bill into "which department spent what."

## Future improvements
- Upgrade the AzureRM provider from v3 to v4 and handle the breaking changes
- Store Terraform state remotely in an Azure Storage Account instead of locally
- Move the Logic App workflow and the action group's Logic App receiver into Terraform, so nothing is built by hand
- Add Azure Policy to deny resources that are missing required tags
- Separate budgets per department (Radiology, Cardiology, Billing)
- Add a **Forecasted** budget alert to warn before the overspend happens
- Add a cost-by-service chart to the Workbook
- Extend the GitHub Actions workflow to run `terraform plan` against Azure using OIDC login (no stored secrets)
- In a real healthcare environment, keep audit logs much longer than 30 days

<details>
<summary><b>How to deploy it yourself</b></summary>

**Prerequisites:** Azure CLI, Terraform, an Azure subscription

```bash
az login
git clone <this-repo>
cd consota-health-azure-cost-governance
cp terraform.tfvars.example terraform.tfvars   # then edit your name and email
```

Update `start_date` in `main.tf` to the first day of the current month, then:

```bash
terraform init
terraform plan
terraform apply
```

**After deploying:**
1. Logic App designer: add the trigger **When an HTTP request is received**, then the **Gmail – Send email (V2)** action. Save it and copy the trigger URL.
2. Connect the Logic App to the action group:
   ```bash
   SUB_ID=$(az account show --query id -o tsv)
   LA_URL="<trigger-url>"
   az monitor action-group update \
     --name ag-consota-alerts-<name> \
     --resource-group rg-consota-costgov-dashboard-<name> \
     --add-action logicapp la-webhook \
       /subscriptions/$SUB_ID/resourceGroups/rg-consota-costgov-dashboard-<name>/providers/Microsoft.Logic/workflows/la-consota-alert-<name> \
       "$LA_URL"
   ```
3. On the action group, set **Enable the common alert schema = Yes** for the Logic App action.
4. Use **Test action group → Budget** to check the emails.

**Cleanup:**
```bash
terraform destroy
```
</details>
