output "id" {
  description = <<-EOT
    Distinguished Name (DN) of the contract — uni/tn-{tenant}/brc-{name}. This
    is the primary cross-module reference: pass it (or the contract's `name`
    within the tenant) into the consuming/providing EPG or ESG's contract
    relations (owned by their own modules).
  EOT
  value       = aci_contract.this.id
}

output "name" {
  description = "The contract name (vzBrCP.name)."
  value       = aci_contract.this.name
}

output "subject_dns" {
  description = "Map of subject key => subject DN (vzSubj) for every managed subject."
  value       = { for k, s in aci_contract_subject.this : k => s.id }
}

output "subject_filter_dns" {
  description = "Map of \"{subject_key}.{filter_key}\" => filter-attachment DN (vzRsSubjFiltAtt) for every managed symmetric filter attachment."
  value       = { for k, f in aci_contract_subject_filter.this : k => f.id }
}
