# Azure OpenAI account with GPT-4 class deployment for investigation agent
# and text-embedding-3-large for RAG.

resource "azurerm_cognitive_account" "openai" {
  name                = "oai-${var.env}-mlfraud-${var.region_short}"
  location            = var.location
  resource_group_name = var.resource_group_name
  kind                = "OpenAI"
  sku_name            = "S0"

  public_network_access_enabled = false
  custom_subdomain_name         = "oai-${var.env}-mlfraud-${var.region_short}"

  identity { type = "SystemAssigned" }

  tags = var.tags
}

resource "azurerm_cognitive_deployment" "gpt4" {
  name                 = "gpt-4o-investigation"
  cognitive_account_id = azurerm_cognitive_account.openai.id

  model {
    format  = "OpenAI"
    name    = var.gpt_model_name
    version = var.gpt_model_version
  }

  scale {
    type     = "Standard"
    capacity = var.gpt_capacity_tpm_thousands
  }
}

resource "azurerm_cognitive_deployment" "embeddings" {
  name                 = "text-embedding-3-large"
  cognitive_account_id = azurerm_cognitive_account.openai.id

  model {
    format  = "OpenAI"
    name    = "text-embedding-3-large"
    version = var.embedding_model_version
  }

  scale {
    type     = "Standard"
    capacity = var.embedding_capacity_tpm_thousands
  }
}
