# ── Keystone: the contract ───────────────────────────────────────────────────
# The contract (vzBrCP) is the ACI policy object that governs reachability
# between EPGs/ESGs; its id is the Distinguished Name uni/tn-{tenant}/brc-{name}.
# `name` is immutable — a change forces a new contract. aci_contract is a
# classic (SDKv2) resource in this provider line and exposes only tenant_dn for
# its parent (no parent_dn attribute), so the parent tenant is wired through
# tenant_dn.
resource "aci_contract" "this" {
  tenant_dn = var.tenant_dn
  name      = var.contract.name

  prio        = var.contract.prio
  scope       = var.contract.scope
  target_dscp = var.contract.target_dscp

  annotation  = var.contract.annotation
  name_alias  = var.contract.name_alias
  description = var.contract.description

  # relation_vz_rs_graph_att (a flat service-graph relation) is deprecated by
  # the provider in favor of relation_vz_rs_subj_graph_att on the subject —
  # intentionally left unset here; see each subject's relation_to_service_graph.
}

# ── Children: subjects ────────────────────────────────────────────────────────
# One aci_contract_subject (vzSubj) per entry, iterated with for_each over a
# keyed map — keyed by the subject name, the stable natural key — so
# inserts/removals never churn the whole set. Each subject is created under
# the contract via contract_dn (aci_contract_subject also has no parent_dn
# attribute in this provider line).
resource "aci_contract_subject" "this" {
  for_each = var.subjects

  contract_dn = aci_contract.this.id
  name        = each.key

  apply_both_directions = each.value.apply_both_directions ? "yes" : "no"
  cons_match_t          = each.value.cons_match_t
  prov_match_t          = each.value.prov_match_t
  rev_flt_ports         = each.value.rev_flt_ports ? "yes" : "no"
  prio                  = each.value.prio
  target_dscp           = each.value.target_dscp

  annotation  = each.value.annotation
  name_alias  = each.value.name_alias
  description = each.value.description

  # Flat relations (classic shape), given by target-object DN. Left unset
  # (null) when the caller does not wire them, so the module never fights
  # provider-computed state.
  relation_vz_rs_subj_graph_att = each.value.relation_to_service_graph
  relation_vz_rs_sdwan_pol      = each.value.relation_to_sdwan_policy

  # Asymmetric (one-way) filtering — only meaningful when
  # apply_both_directions = false. Each direction is its own nested block
  # (SDKv2 TypeSet, max 1), with its own set of filter attachments.
  dynamic "consumer_to_provider" {
    for_each = each.value.consumer_to_provider == null ? [] : [each.value.consumer_to_provider]
    content {
      prio                             = consumer_to_provider.value.prio
      target_dscp                      = consumer_to_provider.value.target_dscp
      relation_vz_rs_in_term_graph_att = consumer_to_provider.value.relation_to_service_graph

      dynamic "relation_vz_rs_filt_att" {
        for_each = consumer_to_provider.value.filters
        content {
          filter_dn         = relation_vz_rs_filt_att.value.filter_dn
          action            = relation_vz_rs_filt_att.value.action
          directives        = relation_vz_rs_filt_att.value.directives
          priority_override = relation_vz_rs_filt_att.value.priority_override
        }
      }
    }
  }

  dynamic "provider_to_consumer" {
    for_each = each.value.provider_to_consumer == null ? [] : [each.value.provider_to_consumer]
    content {
      prio                              = provider_to_consumer.value.prio
      target_dscp                       = provider_to_consumer.value.target_dscp
      relation_vz_rs_out_term_graph_att = provider_to_consumer.value.relation_to_service_graph

      dynamic "relation_vz_rs_filt_att" {
        for_each = provider_to_consumer.value.filters
        content {
          filter_dn         = relation_vz_rs_filt_att.value.filter_dn
          action            = relation_vz_rs_filt_att.value.action
          directives        = relation_vz_rs_filt_att.value.directives
          priority_override = relation_vz_rs_filt_att.value.priority_override
        }
      }
    }
  }
}

# ── Children: symmetric filter attachments ───────────────────────────────────
# One aci_contract_subject_filter (vzRsSubjFiltAtt) per entry, attaching an
# existing filter to a subject for the symmetric (apply_both_directions = true)
# case. Flattened from each subject's own `filters` map so the for_each map is
# keyed by "{subject_key}.{filter_key}" — stable across inserts/removals in
# either dimension.
locals {
  subject_filters = merge([
    for sk, s in var.subjects : {
      for fk, f in s.filters : "${sk}.${fk}" => merge(f, { subject_key = sk })
    }
  ]...)
}

resource "aci_contract_subject_filter" "this" {
  for_each = local.subject_filters

  contract_subject_dn = aci_contract_subject.this[each.value.subject_key].id
  filter_dn           = each.value.filter_dn

  action            = each.value.action
  directives        = each.value.directives
  priority_override = each.value.priority_override
  annotation        = each.value.annotation
  description       = each.value.description
}
