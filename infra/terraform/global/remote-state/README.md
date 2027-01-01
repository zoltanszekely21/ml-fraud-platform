# Terraform Remote State

The platform's Terraform state is stored in an Azure Storage Account in a dedicated subscription. State per environment is separated by key path.

```
azurerm backend
  storage_account_name = "tfstatemlfraud"
  container_name       = "tfstate"
  key                  = "envs/{dev|uat|prod}/terraform.tfstate"
```

State locking is via the Azure blob lease, automatic.

## Bootstrap

The remote-state storage account itself is bootstrapped manually (the chicken-and-egg problem of Terraform-managed state requires this). The bootstrap script is in `infra/scripts/bootstrap-tfstate.sh`.

After bootstrap, state moves to remote.

## Access

- State read/write requires AD group `tf-state-operators-{env}`
- State read-only (for plan/inspection) requires AD group `tf-state-readers-{env}`
- Production state writes require an approved PR + two reviewers
