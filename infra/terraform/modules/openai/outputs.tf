output "account_id"     { value = azurerm_cognitive_account.openai.id }
output "account_endpoint" { value = azurerm_cognitive_account.openai.endpoint }
output "gpt_deployment_name" { value = azurerm_cognitive_deployment.gpt4.name }
output "embedding_deployment_name" { value = azurerm_cognitive_deployment.embeddings.name }
