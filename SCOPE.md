# SCOPE.md — terraform-aci-contract

## Design intent

Manage a Cisco ACI **contract** together with its **subjects** and their **symmetric filter attachments**
as one coherent unit, so a tenant's east-west/north-south filtering policy is authored, versioned, and
reviewed atomically. The contract (`aci_contract`, class `vzBrCP`, DN `uni/tn-{name}/brc-{name}`) is the
keystone; subjects (`aci_contract_subject`, class `vzSubj`) are meaningless without a contract, and
filter attachments (`aci_contract_subject_filter`, class `vzRsSubjFiltAtt`) are meaningless without a
subject, so both live here. The parent tenant, the filters a subject references, and the EPGs/ESGs that
consume or provide this contract are owned by their own modules and consumed by reference.

## In scope

- `aci_contract.this` — the contract (single keystone), including its QoS priority, scope, DSCP marking,
  and the metadata tail.
- `aci_contract_subject.this` — subjects under the contract, created with `for_each` over a typed
  `subjects` map keyed by subject name. Includes each subject's match criteria, reverse-filter-ports
  posture, the deprecation-aware service-graph/SD-WAN relations, and — for asymmetric (one-way) filtering
  — the typed `consumer_to_provider` / `provider_to_consumer` nested blocks (each with their own filter
  attachments).
- `aci_contract_subject_filter.this` — symmetric filter attachments, created with `for_each` over a
  flattened map built from each subject's own `filters` map (keyed `"{subject_key}.{filter_key}"`), used
  when a subject applies the same filter set in both directions (`apply_both_directions = true`, the
  default).

## Out of scope / consumed by DN

- The parent tenant (`tenant_dn`) — owned by `terraform-aci-tenant`, consumed as the contract's `tenant_dn`.
- The filters referenced by `filter_dn` (subject-level and directional-block filter attachments) — owned
  by `terraform-aci-filter` and consumed by DN; this module never creates or edits a filter's own entries.
- The consuming/providing EPGs, ESGs, and external EPGs — owned by `terraform-aci-application-epg`,
  `terraform-aci-endpoint-security-group`, and `terraform-aci-l3-outside`, which wire this contract's `name`
  (within the same tenant) into their own `fvRsCons` / `fvRsProv` relations from the consumer/provider
  side. This module does not manage `aci_relation_to_consumed_contract`, `aci_relation_to_provided_contract`,
  or `aci_relation_to_contract_master` — see **Provider gotchas** for why.
- Any service-graph template or SD-WAN policy referenced by a subject's flat relations — owned by their own
  modules (outside this catalog today) and consumed by DN.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `tenant_dn` | string (DN) | terraform-aci-tenant |
| `contract` | object({...}) | caller (name + QoS priority + scope + DSCP + metadata) |
| `subjects` | map(object({...})) | caller (match criteria, directional filtering, and each subject's own `filters` / `consumer_to_provider.filters` / `provider_to_consumer.filters` maps of `filter_dn` from terraform-aci-filter) |

## 🔑 Required APIC Roles & Privileges

- Role `tenant-admin` (or a custom role with **tenant-security** write privilege) scoped to the tenant's
  security domain, to create/modify the contract, its subjects, and their filter attachments.
- **Read** on every filter referenced by `filter_dn` (subject-level or directional-block level), and on
  any referenced service-graph template or SD-WAN policy.

## Cisco ACI Prerequisites

- A reachable APIC (`ACI_URL`) with the provider configured and authenticated by the caller (never in this
  module); in production, `insecure = false` with proper CA trust.
- The parent tenant exists.
- Every filter referenced by a subject's `filters` (or a directional block's `filters`) exists — or is
  created in the same apply — so the provider's DN validation passes.
- If a subject sets `relation_to_service_graph` / `relation_to_sdwan_policy` (or the equivalent fields
  inside `consumer_to_provider` / `provider_to_consumer`), the referenced service-graph template / SD-WAN
  policy exists.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Contract DN (`uni/tn-{name}/brc-{name}`) | EPG/ESG/external-EPG contract relations (consumed/provided, by name within the tenant) |
| `name` | Contract name | composition / audit; the value EPG/ESG modules reference in their own `fvRsCons` / `fvRsProv` relations |
| `subject_dns` | Map of subject key → subject DN | audits / downstream reference |
| `subject_filter_dns` | Map of `"{subject_key}.{filter_key}"` → filter-attachment DN | audits / downstream reference |

## Provider gotchas

- `contract.name` is immutable (force-new) — a rename replaces the contract, its subjects, and their
  filter attachments.
- `aci_contract` and `aci_contract_subject` are classic (SDKv2) resources in this provider line: they
  expose only `tenant_dn` / `contract_dn` for their parent (no `parent_dn` alternative), booleans render as
  `"yes"`/`"no"` strings, and `consumer_to_provider` / `provider_to_consumer` are genuine nested **blocks**
  (`SchemaConfigModeAttr`-style single blocks, `nesting=set max=1`) — confirmed against the live provider
  schema — not typed attributes assigned with `=`. This module renders them with `dynamic` blocks.
- `aci_contract`'s own `relation_vz_rs_graph_att` is deprecated by the provider in favor of
  `relation_vz_rs_subj_graph_att` on the subject; this module intentionally leaves the contract-level
  relation unset and exposes only the subject-level one (`relation_to_service_graph`).
- `aci_contract` also exposes an inline `filter` / `filter_entry` nested-block pair for legacy, direct
  filter management from within the contract resource itself. This module intentionally does not use it —
  filters are owned by `terraform-aci-filter` and attached to subjects only through `aci_contract_subject_filter`
  / the directional `relation_vz_rs_filt_att` blocks, so filter ownership stays single-sourced.
- **Excluded by design:** `aci_contract_subject_one_way_filter` and the from-the-other-side relation
  resources `aci_relation_to_consumed_contract`, `aci_relation_to_provided_contract`, and
  `aci_relation_to_contract_master`. The three relation resources take an EPG/ESG/external-EPG `parent_dn`
  — not a contract DN — so they belong to the consumer/provider-side modules, not here. The one-way-filter
  resource duplicates the same `vzRsFiltAtt` relationship the subject's own `consumer_to_provider` /
  `provider_to_consumer` blocks already manage, exposes no explicit direction argument of its own in the
  current schema, and the provider's own guidance flags it as conflict-prone alongside
  `aci_contract_subject` — this module keeps one-way filtering single-sourced through the subject's typed
  directional blocks instead.
- `validate_relation_dn` (provider default `true`) fails apply if a referenced filter, service-graph
  template, or SD-WAN policy DN is absent — fix the missing object rather than disabling validation.

## Design decisions

- Per this module suite's composite convention, the keystone is `aci_contract.this`, subjects are a
  `for_each` map keyed by subject name (never `count`), and symmetric filter attachments are a `for_each`
  map flattened from each subject's own `filters` map — inserting or removing a subject or a filter never
  churns the rest of the set.
- Per this suite's secure-by-default convention, the minimal call yields `scope = "context"` (the
  narrowest workable reachability boundary — a VRF — rather than `tenant` or `global`); widening scope is
  an explicit, deliberate override.
- Per this suite's type-is-the-contract convention, every enum (`prio`, `scope`, `target_dscp`,
  `cons_match_t`, `prov_match_t`, filter `action`/`directives`/`priority_override`) is validated at plan
  time against values confirmed live against the provider's own schema.
- Per this suite's identity convention, the contract `id` (its DN) is emitted first, followed by `name`
  (the value downstream EPG/ESG modules actually reference) and maps of subject / filter-attachment DNs.
