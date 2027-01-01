output "aks_cluster_name" { value = module.aks.cluster_name }
output "acr_login_server" { value = module.acr.login_server }
output "openai_endpoint"  { value = module.openai.account_endpoint }
output "search_endpoint"  { value = module.ai_search.search_endpoint }
