variable "tenant_dn" {
  type        = string
  description = <<-EOT
    Distinguished Name (DN) of the parent tenant this contract is created under
    (e.g. module.tenant.id, DN format uni/tn-{name}). Wired to the contract's
    tenant_dn. Required — a contract cannot exist outside a tenant.
  EOT

  validation {
    condition     = can(regex("^uni/tn-", var.tenant_dn))
    error_message = "tenant_dn must be a tenant DN of the form uni/tn-{name}."
  }
}

variable "contract" {
  description = <<-EOT
    The contract to manage (resource aci_contract, class vzBrCP,
    DN uni/tn-{name}/brc-{name}).

    A contract is the ACI policy object that governs east-west and north-south
    reachability between EPGs/ESGs: consumers and providers are wired to it
    (elsewhere, by the EPG/ESG-owning module) and its subjects define which
    filters apply. The minimal call (only `name`) produces the secure default:
    scope narrowed to the VRF (`context`) rather than the whole fabric.

    object({
      name        = string                                     # REQUIRED. Contract name; immutable (force-new). 1-64 chars.
      prio        = optional(string, "unspecified")             # unspecified | level1-level6. QoS priority class for contract-classified traffic.
      scope       = optional(string, "context")                 # global | tenant | application-profile | context. Reachability boundary; narrowest workable ("context", i.e. VRF) by default.
      target_dscp = optional(string, "unspecified")             # unspecified | CS0-CS7 | AF11-AF43 | VA | EF. QoS DSCP marking applied to contract traffic.
      annotation  = optional(string, "orchestrator:terraform")  # ACI annotation marker (kept identifiable).
      name_alias  = optional(string, null)                      # GUI display alias.
      description = optional(string, null)                      # Free-form description.
    })
  EOT

  type = object({
    name        = string
    prio        = optional(string, "unspecified")
    scope       = optional(string, "context")
    target_dscp = optional(string, "unspecified")
    annotation  = optional(string, "orchestrator:terraform")
    name_alias  = optional(string, null)
    description = optional(string, null)
  })

  validation {
    condition     = length(var.contract.name) >= 1 && length(var.contract.name) <= 64
    error_message = "contract.name must be 1-64 characters (the ACI managed-object name limit)."
  }
  validation {
    condition     = can(regex("^[a-zA-Z0-9_.:-]+$", var.contract.name))
    error_message = "contract.name may contain only letters, digits, and the characters _ . : - (ACI naming rules; no spaces)."
  }
  validation {
    condition     = contains(["unspecified", "level1", "level2", "level3", "level4", "level5", "level6"], var.contract.prio)
    error_message = "contract.prio must be one of: unspecified, level1, level2, level3, level4, level5, level6."
  }
  validation {
    condition     = contains(["global", "tenant", "application-profile", "context"], var.contract.scope)
    error_message = "contract.scope must be one of: global, tenant, application-profile, context."
  }
  validation {
    condition = contains([
      "unspecified", "CS0", "CS1", "AF11", "AF12", "AF13", "CS2", "AF21", "AF22", "AF23",
      "CS3", "CS4", "CS5", "CS6", "CS7", "AF31", "AF32", "AF33", "AF41", "AF42", "AF43", "VA", "EF"
    ], var.contract.target_dscp)
    error_message = "contract.target_dscp must be one of: unspecified, CS0-CS7, AF11-AF43, VA, EF."
  }
}

variable "subjects" {
  description = <<-EOT
    Subjects under this contract (resource aci_contract_subject, class vzSubj,
    DN uni/tn-{name}/brc-{name}/subj-{name}), as a map keyed by the subject
    name — the stable natural key. Empty (the default) creates a contract with
    no subjects (no filtering rules yet applied).

    A subject binds one or more filters to the contract, either symmetrically
    (the same filter set applies consumer→provider and provider→consumer, the
    secure/simple default via `apply_both_directions = true`) or asymmetrically
    (independent filter sets per direction via the `consumer_to_provider` /
    `provider_to_consumer` blocks, when `apply_both_directions = false`).

    map(object({
      apply_both_directions = optional(bool, true)              # true: one symmetric filter set (subject.filters). false: independent consumer_to_provider / provider_to_consumer filter sets.
      cons_match_t           = optional(string, "AtleastOne")    # All | AtleastOne | AtmostOne | None. Consumer label match criteria.
      prov_match_t           = optional(string, "AtleastOne")    # All | AtleastOne | AtmostOne | None. Provider label match criteria.
      rev_flt_ports          = optional(bool, true)              # Apply filters to both ingress and egress traffic (reverse filter ports). On by default.
      prio                   = optional(string, "unspecified")   # unspecified | level1-level6.
      target_dscp            = optional(string, "unspecified")   # unspecified | CS0-CS7 | AF11-AF43 | VA | EF.
      annotation             = optional(string, "orchestrator:terraform")
      name_alias             = optional(string, null)
      description            = optional(string, null)

      # Flat relations (classic shape), given by target-object DN. null leaves each unmanaged.
      relation_to_service_graph = optional(string, null)  # vzRsSubjGraphAtt — a service-graph template DN.
      relation_to_sdwan_policy  = optional(string, null)  # vzRsSdwanPol — an SD-WAN policy DN.

      # Symmetric filter attachments (resource aci_contract_subject_filter, class
      # vzRsSubjFiltAtt), used only when apply_both_directions = true. Keyed by
      # a stable local key (filter attachments carry no ACI name of their own).
      filters = optional(map(object({
        filter_dn         = string                              # REQUIRED. DN of the aci_filter this attachment references.
        action             = optional(string, "permit")          # deny | permit.
        directives         = optional(list(string), ["none"])   # Subset of: log | no_stats | none.
        priority_override  = optional(string, "default")        # default | level1 | level2 | level3. Only meaningful when action = "deny".
        annotation         = optional(string, "orchestrator:terraform")
        description        = optional(string, null)
      })), {})

      # Asymmetric (one-way) filtering, consumer -> provider direction. Only
      # meaningful when apply_both_directions = false. null leaves the
      # direction unmanaged (falls back to the provider's own default).
      consumer_to_provider = optional(object({
        prio                      = optional(string, "unspecified")
        target_dscp               = optional(string, "unspecified")
        relation_to_service_graph = optional(string, null)  # vzRsInTermGraphAtt — a service-graph template DN.
        filters = optional(map(object({
          filter_dn         = string
          action             = optional(string, "permit")
          directives         = optional(list(string), ["none"])
          priority_override  = optional(string, "default")
        })), {})
      }), null)

      # Asymmetric (one-way) filtering, provider -> consumer direction. Only
      # meaningful when apply_both_directions = false.
      provider_to_consumer = optional(object({
        prio                      = optional(string, "unspecified")
        target_dscp               = optional(string, "unspecified")
        relation_to_service_graph = optional(string, null)  # vzRsOutTermGraphAtt — a service-graph template DN.
        filters = optional(map(object({
          filter_dn         = string
          action             = optional(string, "permit")
          directives         = optional(list(string), ["none"])
          priority_override  = optional(string, "default")
        })), {})
      }), null)
    }))
  EOT

  type = map(object({
    apply_both_directions = optional(bool, true)
    cons_match_t          = optional(string, "AtleastOne")
    prov_match_t          = optional(string, "AtleastOne")
    rev_flt_ports         = optional(bool, true)
    prio                  = optional(string, "unspecified")
    target_dscp           = optional(string, "unspecified")
    annotation            = optional(string, "orchestrator:terraform")
    name_alias            = optional(string, null)
    description           = optional(string, null)

    relation_to_service_graph = optional(string, null)
    relation_to_sdwan_policy  = optional(string, null)

    filters = optional(map(object({
      filter_dn         = string
      action            = optional(string, "permit")
      directives        = optional(list(string), ["none"])
      priority_override = optional(string, "default")
      annotation        = optional(string, "orchestrator:terraform")
      description       = optional(string, null)
    })), {})

    consumer_to_provider = optional(object({
      prio                      = optional(string, "unspecified")
      target_dscp               = optional(string, "unspecified")
      relation_to_service_graph = optional(string, null)
      filters = optional(map(object({
        filter_dn         = string
        action            = optional(string, "permit")
        directives        = optional(list(string), ["none"])
        priority_override = optional(string, "default")
      })), {})
    }), null)

    provider_to_consumer = optional(object({
      prio                      = optional(string, "unspecified")
      target_dscp               = optional(string, "unspecified")
      relation_to_service_graph = optional(string, null)
      filters = optional(map(object({
        filter_dn         = string
        action            = optional(string, "permit")
        directives        = optional(list(string), ["none"])
        priority_override = optional(string, "default")
      })), {})
    }), null)
  }))
  default = {}

  validation {
    condition = alltrue([
      for k, s in var.subjects : length(k) >= 1 && length(k) <= 64 && can(regex("^[a-zA-Z0-9_.:-]+$", k))
    ])
    error_message = "Every subjects map key (the subject name) must be 1-64 characters, matching ^[a-zA-Z0-9_.:-]+$ (ACI naming rules)."
  }
  validation {
    condition = alltrue([
      for k, s in var.subjects : contains(["All", "AtleastOne", "AtmostOne", "None"], s.cons_match_t)
    ])
    error_message = "Every subjects[*].cons_match_t must be one of: All, AtleastOne, AtmostOne, None."
  }
  validation {
    condition = alltrue([
      for k, s in var.subjects : contains(["All", "AtleastOne", "AtmostOne", "None"], s.prov_match_t)
    ])
    error_message = "Every subjects[*].prov_match_t must be one of: All, AtleastOne, AtmostOne, None."
  }
  validation {
    condition = alltrue([
      for k, s in var.subjects : contains(["unspecified", "level1", "level2", "level3", "level4", "level5", "level6"], s.prio)
    ])
    error_message = "Every subjects[*].prio must be one of: unspecified, level1, level2, level3, level4, level5, level6."
  }
  validation {
    condition = alltrue([
      for k, s in var.subjects : contains([
        "unspecified", "CS0", "CS1", "AF11", "AF12", "AF13", "CS2", "AF21", "AF22", "AF23",
        "CS3", "CS4", "CS5", "CS6", "CS7", "AF31", "AF32", "AF33", "AF41", "AF42", "AF43", "VA", "EF"
      ], s.target_dscp)
    ])
    error_message = "Every subjects[*].target_dscp must be one of: unspecified, CS0-CS7, AF11-AF43, VA, EF."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for fk, f in s.filters : contains(["deny", "permit"], f.action)
      ]
    ]))
    error_message = "Every subjects[*].filters[*].action must be one of: deny, permit."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for fk, f in s.filters : alltrue([
          for d in f.directives : contains(["log", "no_stats", "none"], d)
        ])
      ]
    ]))
    error_message = "Every subjects[*].filters[*].directives entry must be a subset of: log, no_stats, none."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for fk, f in s.filters : contains(["default", "level1", "level2", "level3"], f.priority_override)
      ]
    ]))
    error_message = "Every subjects[*].filters[*].priority_override must be one of: default, level1, level2, level3."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for d in [s.consumer_to_provider, s.provider_to_consumer] : (
          d == null ? true : contains(["unspecified", "level1", "level2", "level3", "level4", "level5", "level6"], d.prio)
        )
      ]
    ]))
    error_message = "Every subjects[*].consumer_to_provider/provider_to_consumer.prio must be one of: unspecified, level1, level2, level3, level4, level5, level6."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for d in [s.consumer_to_provider, s.provider_to_consumer] : (
          d == null ? true : contains([
            "unspecified", "CS0", "CS1", "AF11", "AF12", "AF13", "CS2", "AF21", "AF22", "AF23",
            "CS3", "CS4", "CS5", "CS6", "CS7", "AF31", "AF32", "AF33", "AF41", "AF42", "AF43", "VA", "EF"
          ], d.target_dscp)
        )
      ]
    ]))
    error_message = "Every subjects[*].consumer_to_provider/provider_to_consumer.target_dscp must be one of: unspecified, CS0-CS7, AF11-AF43, VA, EF."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for d in [s.consumer_to_provider, s.provider_to_consumer] : (
          d == null ? true : alltrue([
            for fk, f in d.filters : contains(["deny", "permit"], f.action)
          ])
        )
      ]
    ]))
    error_message = "Every subjects[*].consumer_to_provider/provider_to_consumer.filters[*].action must be one of: deny, permit."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for d in [s.consumer_to_provider, s.provider_to_consumer] : (
          d == null ? true : alltrue([
            for fk, f in d.filters : alltrue([
              for dv in f.directives : contains(["log", "no_stats", "none"], dv)
            ])
          ])
        )
      ]
    ]))
    error_message = "Every subjects[*].consumer_to_provider/provider_to_consumer.filters[*].directives entry must be a subset of: log, no_stats, none."
  }
  validation {
    condition = alltrue(flatten([
      for k, s in var.subjects : [
        for d in [s.consumer_to_provider, s.provider_to_consumer] : (
          d == null ? true : alltrue([
            for fk, f in d.filters : contains(["default", "level1", "level2", "level3"], f.priority_override)
          ])
        )
      ]
    ]))
    error_message = "Every subjects[*].consumer_to_provider/provider_to_consumer.filters[*].priority_override must be one of: default, level1, level2, level3."
  }
}
