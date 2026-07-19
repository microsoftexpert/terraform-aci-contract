# 💙 Cisco ACI **Contract** Terraform Module

> Manage a Cisco ACI **contract**, its **subjects**, and their **symmetric filter attachments** — the tenant's east-west/north-south reachability policy (class `vzBrCP`, DN `uni/tn-{name}/brc-{name}`) — as a typed, secure-by-default building block targeting `CiscoDevNet/aci ~> 2.20`.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.3.0-7B42BC?logo=terraform&logoColor=white)
![Provider](https://img.shields.io/badge/CiscoDevNet%2Faci-~%3E%202.20-00BCEB?logo=cisco&logoColor=white)
![Module Version](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![Type](https://img.shields.io/badge/type-composite-8957E5)
![Resources](https://img.shields.io/badge/resources-3-2E7D32)

## 🧩 Overview

This module manages an ACI contract together with its subjects and their symmetric filter attachments as one coherent, secure-by-default unit:

- 📜 **The contract** (`aci_contract.this`) — the policy object that governs reachability between EPGs/ESGs, addressed by the Distinguished Name `uni/tn-{tenant}/brc-{name}`.
- 📑 **Subjects** (`aci_contract_subject.this`, `for_each`) — the filtering rules that live under the contract, keyed by subject name, each choosing between symmetric (one filter set, both directions) and asymmetric (independent consumer→provider / provider→consumer filter sets) filtering.
- 🧷 **Symmetric filter attachments** (`aci_contract_subject_filter.this`, `for_each`) — existing filters attached to a subject for the common, symmetric case, keyed by `"{subject_key}.{filter_key}"`.
- 🛡️ **A narrow reachability scope by default** — `scope = "context"` (the contract's VRF), not `tenant` or `global`.
- 🔗 **By-DN filter references** — filters themselves are owned by `terraform-aci-filter` and consumed here purely by DN; this module never edits a filter's own entries.
- 🔑 **Scope, not credentials** — the contract takes its parent tenant DN (`tenant_dn`) as a required input; authentication and the APIC URL are the caller's provider concern and are never module variables.

> 💡 **Why it matters:** a contract is where an EPG's or ESG's actual permitted traffic gets decided — the consumer/provider relationship only grants *eligibility* to communicate; the contract's subjects and their filters decide *what* is allowed. A narrowly-scoped contract with precisely-defined subjects keeps a tenant's segmentation intent legible and auditable instead of degenerating into a fabric-wide allow-list.

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support
in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules
actively maintained and continually improving. Thank you for being part of the community!

## 🗺️ Where this fits in the family

```mermaid
graph LR
  tenant["terraform-aci-tenant"]:::sib
  contract["terraform-aci-contract (this module)"]:::this
  vzbrcp["aci_contract - class vzBrCP - DN uni/tn-{t}/brc-{n}"]:::keystone
  subj["aci_contract_subject - class vzSubj (for_each)"]:::keystone
  filt["aci_contract_subject_filter - class vzRsSubjFiltAtt (for_each)"]:::keystone
  filter["terraform-aci-filter"]:::sib
  epg["terraform-aci-application-epg"]:::sib
  esg["terraform-aci-endpoint-security-group"]:::sib
  l3out["terraform-aci-l3-outside"]:::sib

  tenant -->|"tenant_dn"| contract
  contract -->|"manages"| vzbrcp
  contract -->|"for_each subjects"| subj
  subj -->|"for_each filters"| filt
  filter -->|"filter_dn (by DN)"| filt
  contract -->|"id / name (consumed contract)"| epg
  contract -->|"id / name (provided contract)"| esg
  contract -->|"id / name (external EPG contract)"| l3out

  classDef this fill:#00BCEB,color:#fff,stroke:#00BCEB;
  classDef keystone fill:#0D274D,color:#fff,stroke:#0D274D;
  classDef sib fill:#f5f5f5,color:#333,stroke:#cccccc;
```

The contract sits between the tenant (its parent, via `tenant_dn`) and the EPGs/ESGs/external EPGs that reference it. Those consumer/provider bindings are wired from the *other* side — by the EPG/ESG-owning modules, using this contract's `name` within the same tenant — so this module never takes an EPG or ESG DN as an input.

## 🧬 What this module builds

```mermaid
graph TD
  tdn["tenant_dn (required)"]:::in
  ct["contract object (priority + scope + DSCP + metadata)"]:::in
  sj["subjects map (for_each, incl. one-way filtering)"]:::in
  this["aci_contract.this (keystone, vzBrCP)"]:::this
  subj["aci_contract_subject.this (for_each, vzSubj)"]:::this
  sf["aci_contract_subject_filter.this (for_each, vzRsSubjFiltAtt)"]:::this
  oid["output: id (contract DN)"]:::out
  osd["output: subject_dns (map)"]:::out
  osf["output: subject_filter_dns (map)"]:::out

  tdn --> this
  ct --> this
  this --> subj
  sj --> subj
  subj --> sf
  sj --> sf
  this --> oid
  subj --> osd
  sf --> osf

  classDef this fill:#00BCEB,color:#fff,stroke:#00BCEB;
  classDef in fill:#f5f5f5,color:#333,stroke:#cccccc;
  classDef out fill:#eeeeff,color:#333,stroke:#9999ff;
```

**Resource inventory**

| Resource | Name | Cardinality | Role |
|---|---|---|---|
| `aci_contract` | `this` | 1 (keystone) | The contract / reachability policy object (`vzBrCP`). |
| `aci_contract_subject` | `this` | 0..N (`for_each` over `subjects`) | Filtering rules under the contract (`vzSubj`), symmetric or asymmetric. |
| `aci_contract_subject_filter` | `this` | 0..N (`for_each`, flattened from each subject's `filters` map) | Symmetric filter attachments (`vzRsSubjFiltAtt`). |

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform | `>= 1.3.0` (uses `optional()` object defaults) |
| Provider | `CiscoDevNet/aci ~> 2.20` |
| Provider block | **None in this module** — the caller configures and authenticates the provider (username/password, X.509 signature, or login domain) out of band. |
| Scope | Tenant-scoped — requires a parent `tenant_dn`. |

**Schema notes that bite** (verified against the live provider schema):

- 🔒 **`contract.name` is immutable.** Changing it forces replacement of the contract — and every subject and filter attachment under it. Treat renames as migrations.
- ℹ️ **`aci_contract` and `aci_contract_subject` are classic (SDKv2) resources** in this provider line — they expose only `tenant_dn` / `contract_dn` for their parent (no `parent_dn` alternative), and booleans (`apply_both_directions`, `rev_flt_ports`) render as `"yes"`/`"no"` strings under the hood. This module surfaces them as `bool` and renders the string form in `main.tf`.
- ⚠️ **`consumer_to_provider` / `provider_to_consumer` are real nested blocks, not typed attributes.** Confirmed directly against the live provider schema: they are `nesting=set, max=1` blocks (and their child `relation_vz_rs_filt_att` is itself a repeatable block), so this module renders them with `dynamic` blocks rather than an `=` object assignment.
- ⚠️ **`relation_vz_rs_graph_att` (on the contract) is deprecated** by the provider in favor of `relation_vz_rs_subj_graph_att` on the subject. This module intentionally leaves the contract-level relation unset and exposes only the subject-level `relation_to_service_graph`.
- ℹ️ **The contract's own inline `filter` / `filter_entry` nested blocks are intentionally unused.** `aci_contract`'s schema also supports managing filters directly inline for backward compatibility; this module keeps filter ownership single-sourced in `terraform-aci-filter` and attaches existing filters to subjects only through `aci_contract_subject_filter` / the directional `relation_vz_rs_filt_att` blocks.
- ℹ️ **One-way filtering is modeled through the subject, not a standalone resource.** `aci_contract_subject_one_way_filter` duplicates the same `vzRsFiltAtt` relationship the subject's own `consumer_to_provider` / `provider_to_consumer` blocks already manage, carries no explicit direction argument of its own in the current schema, and the provider's own guidance flags it as conflict-prone alongside `aci_contract_subject` — this module deliberately excludes it (see `SCOPE.md`).
- ⚠️ **`validate_relation_dn` (provider default `true`)** fails the apply if a referenced filter, service-graph template, or SD-WAN policy DN is absent — fix the missing object rather than disabling validation.

## 🔑 Required APIC Roles & Privileges

Scope the caller's APIC login to the least privilege this module needs:

- **Create / modify the contract, its subjects, and their filter attachments:** the `tenant-admin` role (or a custom role with **tenant-security** write privilege), scoped to the tenant's own security domain.
- **Referenced filters, service-graph templates, and SD-WAN policies:** **read** privilege on each object named by a `filter_dn` / `relation_to_service_graph` / `relation_to_sdwan_policy`.

The module never sees a credential — authentication is a provider/caller concern supplied out of band (e.g. `ACI_USERNAME` / `ACI_PASSWORD`, or `ACI_PRIVATE_KEY` / `ACI_CERT_NAME` for signature-based auth).

## Cisco ACI Prerequisites

- A reachable Cisco APIC (`ACI_URL`) whose version is compatible with the `~> 2.20` provider, with the provider configured and authenticated by the caller. In production, set `insecure = false` with proper CA trust — the provider's own default (`insecure = true`) is not a safe steady state.
- The parent tenant (`tenant_dn`) already exists.
- Every filter referenced by a subject's `filters` (or a directional block's `filters`) exists (or is created in the same apply) so the provider's DN validation passes.
- Any service-graph template or SD-WAN policy referenced by a subject's flat relations already exists.

## 📁 Module Structure

```
terraform-aci-contract/
├── providers.tf     # terraform{} + required_providers (aci ~> 2.20); no provider block
├── variables.tf     # tenant_dn + contract object + subjects map — deeply typed, secure defaults, heredoc schema, validations
├── main.tf          # aci_contract.this (keystone) + aci_contract_subject.this + aci_contract_subject_filter.this (for_each children)
├── outputs.tf       # id (the contract DN) first, then name, subject_dns, subject_filter_dns
├── README.md        # this document
├── SCOPE.md         # cross-module contract (scope, consumes/emits, roles, prerequisites)
├── LICENSE          # MIT
└── .gitignore       # canonical library ignore set
```

## ⚙️ Quick Start

```hcl
# The caller configures the provider (authentication is out of band).
provider "aci" {
  # username / password, or private_key + cert_name for signature auth;
  # url = "https://apic.example.com"; set insecure = false in production.
}

module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id # from terraform-aci-tenant
  contract  = { name = "web-to-app" }
}

output "contract_name" {
  value = module.contract.name # wire this into an EPG/ESG's consumed/provided contract relation
}
```

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Typical source |
|---|---|---|
| `tenant_dn` | string (DN) | terraform-aci-tenant |
| `contract` | `object({...})` | caller (name + QoS priority + scope + DSCP + metadata) |
| `subjects` | `map(object({...}))` | caller (match criteria, directional filtering, and `filter_dn` references from terraform-aci-filter) |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | Contract DN (`uni/tn-{name}/brc-{name}`) — primary reference | audits / downstream policy |
| `name` | Contract name | EPG/ESG/external-EPG contract relations (consumed/provided, by name within the tenant) |
| `subject_dns` | Map of subject key → subject DN | audits / downstream reference |
| `subject_filter_dns` | Map of `"{subject_key}.{filter_key}"` → filter-attachment DN | audits / downstream reference |

## 📚 Example Library

<details><summary><strong>1 · Minimal — a contract with secure defaults</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }
}
```

> 💡 The minimal call creates only the contract, scoped to `context` (its VRF) — the narrowest workable reachability boundary. No subjects and no filtering rules exist yet, so nothing is permitted until a subject is added.
</details>

<details><summary><strong>2 · Widening scope deliberately (tenant-wide reachability)</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract = {
    name  = "shared-services"
    scope = "tenant"
  }
}
```

> ⚠️ `scope = "tenant"` lets this contract be consumed/provided across every VRF in the tenant, not just the one it was defined against. Widen only for genuinely shared-services contracts; `scope = "global"` (fabric-wide) should be rarer still.
</details>

<details><summary><strong>3 · A symmetric subject with a single filter</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }

  subjects = {
    "allow-https" = {
      filters = {
        "https" = { filter_dn = module.filter_https.id }
      }
    }
  }
}
```

> 💡 `apply_both_directions` defaults to `true`, so `filters["https"]` is attached symmetrically — the same filter governs both consumer→provider and provider→consumer traffic. `filter_dn` references an existing filter (owned by `terraform-aci-filter`) by DN.
</details>

<details><summary><strong>4 · Multiple filters on one subject</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }

  subjects = {
    "allow-web" = {
      filters = {
        "https" = { filter_dn = module.filter_https.id }
        "http"  = { filter_dn = module.filter_http.id }
      }
    }
  }
}
```

> ℹ️ Each entry in a subject's `filters` map becomes its own `aci_contract_subject_filter` resource, keyed `"allow-web.https"` / `"allow-web.http"` — order-independent, and safe to add or remove filters without touching the others.
</details>

<details><summary><strong>5 · Multiple subjects for distinct traffic classes</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }

  subjects = {
    "allow-https" = { filters = { "https" = { filter_dn = module.filter_https.id } } }
    "allow-dns"   = { filters = { "dns" = { filter_dn = module.filter_dns.id } } }
  }
}
```

> ℹ️ `subjects` is a map keyed by subject name — the stable natural key — so each subject is addressed independently in state.
</details>

<details><summary><strong>6 · A deny filter with logging</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }

  subjects = {
    "block-telnet" = {
      filters = {
        "telnet" = {
          filter_dn         = module.filter_telnet.id
          action             = "deny"
          directives         = ["log"]
          priority_override  = "level1"
        }
      }
    }
  }
}
```

> 🔒 `priority_override` only takes effect when `action = "deny"` — it sets the QoS tier the deny is enforced at in hardware. `directives = ["log"]` records hits against this rule for audit.
</details>

<details><summary><strong>7 · Asymmetric (one-way) filtering</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "client-to-server" }

  subjects = {
    "one-way" = {
      apply_both_directions = false

      consumer_to_provider = {
        filters = {
          "https" = { filter_dn = module.filter_https.id }
        }
      }
      provider_to_consumer = {
        filters = {
          "https-return" = { filter_dn = module.filter_https_return.id, action = "permit" }
        }
      }
    }
  }
}
```

> ⚠️ Setting `apply_both_directions = false` switches the subject to independent `consumer_to_provider` / `provider_to_consumer` filter sets — required when the permitted traffic genuinely differs by direction (e.g. a request filter vs. a narrower return-traffic filter).
</details>

<details><summary><strong>8 · Match criteria for multi-provider/multi-consumer contracts</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }

  subjects = {
    "allow-https" = {
      prov_match_t = "AtleastOne"
      cons_match_t = "All"
      filters      = { "https" = { filter_dn = module.filter_https.id } }
    }
  }
}
```

> ℹ️ `cons_match_t` / `prov_match_t` govern how multiple provider-label or consumer-label matches combine (`All`, `AtleastOne`, `AtmostOne`, `None`) when several EPGs provide or consume the same contract with labels.
</details>

<details><summary><strong>9 · QoS priority and DSCP marking</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract = {
    name        = "voice-signaling"
    prio        = "level1"
    target_dscp = "EF"
  }

  subjects = {
    "sip" = {
      prio        = "level1"
      target_dscp = "EF"
      filters     = { "sip" = { filter_dn = module.filter_sip.id } }
    }
  }
}
```

> ℹ️ `prio` sets the contract/subject's QoS priority class; `target_dscp` re-marks matching traffic's DSCP value (here `EF`, Expedited Forwarding, for latency-sensitive signaling).
</details>

<details><summary><strong>10 · A service-graph relation on a subject</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }

  subjects = {
    "allow-https" = {
      filters                    = { "https" = { filter_dn = module.filter_https.id } }
      relation_to_service_graph  = module.service_graph.id
    }
  }
}
```

> ⚠️ The referenced service-graph template must exist (or be created in the same apply). With `validate_relation_dn` at its default of `true`, a dangling relation fails at apply.
</details>

<details><summary><strong>11 · Display alias and description</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract = {
    name        = "web-to-app"
    name_alias  = "Web-to-App-Tier"
    description = "Permits HTTPS from the web tier to the app tier"
  }
}
```

> ℹ️ `name_alias` is a display alias shown in the APIC GUI; `name` remains the immutable identity encoded in the DN.
</details>

<details><summary><strong>12 · A fully-specified contract (metadata + multiple subjects combined)</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract = {
    name        = "web-to-app"
    name_alias  = "Web-to-App-Tier"
    description = "Permits web-tier to app-tier traffic"
    prio        = "level3"
  }

  subjects = {
    "allow-https" = {
      description = "HTTPS from web to app"
      filters     = { "https" = { filter_dn = module.filter_https.id } }
    }
    "allow-dns" = {
      description = "DNS resolution"
      filters     = { "dns" = { filter_dn = module.filter_dns.id } }
    }
  }
}
```

</details>

<details><summary><strong>13 · Many contracts from one definition (caller-side for_each)</strong></summary>

```hcl
locals {
  contracts = {
    "web-to-app" = { name = "web-to-app" }
    "app-to-db"  = { name = "app-to-db" }
  }
}

module "contracts" {
  source   = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"
  for_each = local.contracts

  tenant_dn = module.tenant.id
  contract  = each.value
}

output "contract_names" {
  value = { for k, m in module.contracts : k => m.name }
}
```

> 💡 Instantiate the module with `for_each` at the caller level to manage a fleet of contracts from a single, auditable map.
</details>

<details><summary><strong>14 · Reading outputs for downstream wiring</strong></summary>

```hcl
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app" }

  subjects = {
    "allow-https" = { filters = { "https" = { filter_dn = module.filter_https.id } } }
  }
}

output "contract_dn"         { value = module.contract.id }                 # uni/tn-core-prod/brc-web-to-app
output "contract_name"       { value = module.contract.name }
output "subject_dns"         { value = module.contract.subject_dns }
output "subject_filter_dns"  { value = module.contract.subject_filter_dns }
```

</details>

<details><summary><strong>15 · 🏗️ End-to-end composition — tenant → filter → contract → EPG consume/provide</strong></summary>

```hcl
provider "aci" {
  # configured + authenticated by the caller; insecure = false in production
}

# 1) The tenant — the root everything nests under.
module "tenant" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-tenant.git?ref=v1.0.0"
  tenant = { name = "core-prod", description = "Core production tenant" }
}

# 2) A filter with its classification entries (owned by terraform-aci-filter).
module "filter_https" {
  source    = "git::https://github.com/microsoftexpert/terraform-aci-filter.git?ref=v1.0.0"
  tenant_dn = module.tenant.id
  filter    = { name = "https" }
  entries = {
    "https" = { ip_protocol = "tcp", destination_from_port = "443", destination_to_port = "443" }
  }
}

# 3) This module: a contract with a subject attaching that filter.
module "contract" {
  source = "git::https://github.com/microsoftexpert/terraform-aci-contract.git?ref=v1.0.0"

  tenant_dn = module.tenant.id
  contract  = { name = "web-to-app", description = "Web tier to app tier" }

  subjects = {
    "allow-https" = {
      filters = { "https" = { filter_dn = module.filter_https.id } }
    }
  }
}

# 4) A VRF, bridge domain, application profile, and EPGs that consume/provide
#    this contract by name — wired from the EPG-owning module, not from here.
module "vrf" {
  source    = "git::https://github.com/microsoftexpert/terraform-aci-vrf.git?ref=v1.0.0"
  tenant_dn = module.tenant.id
  vrf       = { name = "core-vrf" }
}

module "bd" {
  source        = "git::https://github.com/microsoftexpert/terraform-aci-bridge-domain.git?ref=v1.0.0"
  tenant_dn     = module.tenant.id
  bridge_domain = { name = "app-bd", relation_to_vrf = { vrf_name = module.vrf.name } }
}

module "ap" {
  source              = "git::https://github.com/microsoftexpert/terraform-aci-application-profile.git?ref=v1.0.0"
  tenant_dn           = module.tenant.id
  application_profile = { name = "payments" }
}

# module "epg_web" / module "epg_app" (terraform-aci-application-epg) would each
# bind bridge_domain_dn = module.bd.id and reference module.contract.name in
# their own consumed / provided contract relations — web-to-app.

output "contract_dn" { value = module.contract.id }
```

> 🏗️ One tenant, a filter, and a contract with a subject in; a fully-scoped reachability policy out. The application-EPG module wires `module.contract.name` into its own consumer/provider relation — this module never reaches across into an EPG or ESG.
</details>

## 📥 Inputs

| Name | Type | Required | Default | Description |
|---|---|:--:|---|---|
| `tenant_dn` | `string` | ✅ | — | Parent tenant DN (`uni/tn-{name}`); wired to the contract's `tenant_dn`. |
| `contract` | `object({...})` | ✅ | — | The contract: name, QoS priority, scope, DSCP marking, and metadata tail. |
| `subjects` | `map(object({...}))` | ➖ | `{}` | Subjects under the contract, keyed by subject name — match criteria, directional filtering, and filter attachments. |

<details><summary><strong>Full input schema (from <code>variables.tf</code>)</strong></summary>

```hcl
variable "tenant_dn" {
  type = string
  # validation: must match ^uni/tn- (a tenant DN)
}

variable "contract" {
  type = object({
    name        = string                                     # REQUIRED, immutable (force-new), 1-64 chars
    prio        = optional(string, "unspecified")             # unspecified | level1-level6
    scope       = optional(string, "context")                 # global | tenant | application-profile | context
    target_dscp = optional(string, "unspecified")             # unspecified | CS0-CS7 | AF11-AF43 | VA | EF
    annotation  = optional(string, "orchestrator:terraform")  # ACI annotation marker
    name_alias  = optional(string, null)                      # GUI display alias
    description = optional(string, null)                      # Free-form description
  })
  # validations: name length/charset; prio, scope, target_dscp enums
}

variable "subjects" {
  type = map(object({
    apply_both_directions = optional(bool, true)             # true: symmetric filters. false: directional filter sets.
    cons_match_t           = optional(string, "AtleastOne")   # All | AtleastOne | AtmostOne | None
    prov_match_t           = optional(string, "AtleastOne")   # All | AtleastOne | AtmostOne | None
    rev_flt_ports          = optional(bool, true)             # apply filters to ingress + egress
    prio                   = optional(string, "unspecified")
    target_dscp            = optional(string, "unspecified")
    annotation             = optional(string, "orchestrator:terraform")
    name_alias             = optional(string, null)
    description            = optional(string, null)

    relation_to_service_graph = optional(string, null)  # vzRsSubjGraphAtt, by DN
    relation_to_sdwan_policy  = optional(string, null)  # vzRsSdwanPol, by DN

    filters = optional(map(object({                     # symmetric filter attachments (aci_contract_subject_filter)
      filter_dn         = string                        # REQUIRED — DN of the aci_filter
      action             = optional(string, "permit")    # deny | permit
      directives         = optional(list(string), ["none"])  # subset of: log | no_stats | none
      priority_override  = optional(string, "default")   # default | level1 | level2 | level3
      annotation         = optional(string, "orchestrator:terraform")
      description        = optional(string, null)
    })), {})

    consumer_to_provider = optional(object({             # one-way filtering, consumer -> provider
      prio                      = optional(string, "unspecified")
      target_dscp               = optional(string, "unspecified")
      relation_to_service_graph = optional(string, null) # vzRsInTermGraphAtt, by DN
      filters = optional(map(object({
        filter_dn         = string
        action             = optional(string, "permit")
        directives         = optional(list(string), ["none"])
        priority_override  = optional(string, "default")
      })), {})
    }), null)

    provider_to_consumer = optional(object({             # one-way filtering, provider -> consumer
      prio                      = optional(string, "unspecified")
      target_dscp               = optional(string, "unspecified")
      relation_to_service_graph = optional(string, null) # vzRsOutTermGraphAtt, by DN
      filters = optional(map(object({
        filter_dn         = string
        action             = optional(string, "permit")
        directives         = optional(list(string), ["none"])
        priority_override  = optional(string, "default")
      })), {})
    }), null)
  }))
  default = {}
  # validations: subject-name key length/charset; every enum on the subject,
  # its filters, and both directional blocks' filters
}
```

</details>

## 🧾 Outputs

| Output | Description | Notes |
|---|---|---|
| `id` | Contract Distinguished Name (`uni/tn-{tenant}/brc-{name}`) | Primary cross-module reference. |
| `name` | Contract name | The value consumer/provider EPG/ESG modules reference in their own contract relations. |
| `subject_dns` | Map of subject key → subject DN | For downstream reference / audit. |
| `subject_filter_dns` | Map of `"{subject_key}.{filter_key}"` → filter-attachment DN | For downstream reference / audit. |

## 🧠 Architecture Notes

- **Three resources, one keystone.** `aci_contract.this` is the keystone; `aci_contract_subject.this` is iterated with `for_each` over the `subjects` map; `aci_contract_subject_filter.this` is iterated with `for_each` over a **flattened** map built in a `locals` block from each subject's own `filters` map, keyed `"{subject_key}.{filter_key}"` — stable across inserts/removals in either dimension.
- **Classic (SDKv2) parent wiring.** Both the contract and the subject expose only `tenant_dn` / `contract_dn` for their parent in this provider line — there is no `parent_dn` alternative to prefer here, unlike the migrated bridge-domain/tenant resources elsewhere in this suite.
- **Genuine nested blocks, not typed attributes.** `consumer_to_provider` / `provider_to_consumer` are real HCL blocks (confirmed against the live schema), so this module renders them with `dynamic` blocks — including a nested `dynamic "relation_vz_rs_filt_att"` for each direction's own filter set.
- **Boolean ergonomics.** `apply_both_directions` and `rev_flt_ports` are surfaced as Terraform `bool` and rendered to the provider's `"yes"`/`"no"` strings in `main.tf`.
- **Filter ownership stays single-sourced.** This module never edits a filter's own entries and never uses `aci_contract`'s inline `filter` block — filters are created by `terraform-aci-filter` and consumed here purely by `filter_dn`.
- **One-way filtering without the standalone resource.** Asymmetric filtering is modeled through the subject's own typed `consumer_to_provider` / `provider_to_consumer` blocks rather than the separate, direction-ambiguous `aci_contract_subject_one_way_filter` resource (excluded — see `SCOPE.md`).
- **Secure by default.** The minimal call yields `scope = "context"` (narrowest workable reachability) and creates no subjects — nothing is permitted until a subject and its filters are explicitly added.

## 🧱 Design Principles

| Concern | Secure default | How to opt out (deliberately) |
|---|---|---|
| `contract.scope` | `context` — reachability limited to the contract's VRF | Set `tenant` or `global` explicitly for genuinely shared-services / fabric-wide contracts. |
| `subjects` | `{}` — no subjects, no filtering rules, nothing permitted | Add subjects with explicit `filters` to permit specific traffic. |
| `subjects[*].apply_both_directions` | `true` — one symmetric, auditable filter set | Set `false` and use `consumer_to_provider` / `provider_to_consumer` only when directions genuinely differ. |
| `subjects[*].filters[*].action` | `permit` | Set `deny` (with an explicit `priority_override`) to enforce a block within a subject. |
| `contract.annotation` | `orchestrator:terraform` — Terraform-managed objects stay identifiable in APIC | Extend the marker; do not blank it. |
| Filter ownership | Filters are never created inline; only referenced by `filter_dn` | n/a — manage filter entries in `terraform-aci-filter`. |
| Transport (provider) | This suite instructs callers to set `insecure = false` with CA trust | The provider default is `insecure = true`; do not keep it as a steady state. |
| Secrets | None accepted or emitted | n/a — the contract carries no secret material; credentials are provider config. |

## 🚀 Runbook

```bash
# From the module directory (offline, no credentials, no backend):
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the module by immutable tag: `?ref=v1.0.0` — never a branch.
- This module is plan-only from the library's perspective. A human runs `terraform plan` / `apply` against a sub-production APIC from their own pipeline, with a login scoped to the permissions above. No cloud apply happens here.

## 🧪 Testing

The offline proof gate for this module:

- ✅ `terraform validate` — parses the module, resolves the `contract` and `subjects` object types, runs the name/enum validations (confirmed against the live provider schema), and confirms every argument and nested block exists in the provider schema.
- ✅ `terraform fmt -check` — canonical formatting.
- ⛔ **Not exercised offline** (only a real `plan` / `apply` against an APIC covers these): DN validation of `filter_dn` / `relation_to_service_graph` / `relation_to_sdwan_policy` (server-side `validate_relation_dn`), APIC-side name-collision checks, and the computed DNs returned as `id` / `subject_dns` / `subject_filter_dns`.

## 💬 Example Output

```text
$ terraform output
id   = "uni/tn-core-prod/brc-web-to-app"
name = "web-to-app"
subject_dns = {
  "allow-https" = "uni/tn-core-prod/brc-web-to-app/subj-allow-https"
}
subject_filter_dns = {
  "allow-https.https" = "uni/tn-core-prod/brc-web-to-app/subj-allow-https/rssubjFiltAtt-https"
}
```

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `contract.name must be 1-64 characters` | Name is empty or too long | Use a 1-64 character name. |
| `contract.name may contain only letters, digits, and the characters _ . : -` | Name has spaces or unsupported characters | Remove spaces/special characters (ACI naming rules). |
| Changing `contract.name` wants to destroy/recreate the contract | `name` is immutable (force-new) | Treat a rename as a migration; expect the contract, its subjects, and their filter attachments to be replaced. |
| `... must be one of: All, AtleastOne, AtmostOne, None` (or similar enum error) | A match-criteria or QoS field is outside its closed enum | Use one of the documented values for that field. |
| Apply fails validating a `filter_dn` / `relation_to_service_graph` / `relation_to_sdwan_policy` | The referenced object does not exist yet | Create the referenced filter/service-graph template/policy first (or in the same apply); do not disable `validate_relation_dn`. |
| EPGs bound by this contract still can't reach each other | No subject/filter permits the traffic, or the EPGs aren't wired as consumer/provider | Add a subject with the right `filters`; confirm the EPG/ESG modules wired their own consumed/provided contract relations to this contract's `name`. |
| A one-way subject behaves symmetrically (or vice versa) | `apply_both_directions` set to the wrong value for the intent | Set `true` for one shared filter set, `false` with distinct `consumer_to_provider` / `provider_to_consumer` filters for asymmetric traffic. |
| `Post ... 401` / authentication error | Provider not configured or wrong credentials | Configure the `aci` provider with valid credentials and `url`; prefer signature auth for automation. |

## 🔗 Related Docs

- Cisco ACI provider — [`aci_contract`](https://registry.terraform.io/providers/CiscoDevNet/aci/latest/docs/resources/contract)
- Cisco ACI provider — [`aci_contract_subject`](https://registry.terraform.io/providers/CiscoDevNet/aci/latest/docs/resources/contract_subject)
- Cisco ACI provider — [`aci_contract_subject_filter`](https://registry.terraform.io/providers/CiscoDevNet/aci/latest/docs/resources/contract_subject_filter)
- Cisco ACI provider — [provider configuration & authentication](https://registry.terraform.io/providers/CiscoDevNet/aci/latest/docs)
- Cisco APIC object model — classes `vzBrCP` (contract), `vzSubj` (subject), and `vzRsSubjFiltAtt` (filter attachment).
- Sibling modules: `terraform-aci-tenant`, `terraform-aci-filter`, `terraform-aci-application-epg`, `terraform-aci-endpoint-security-group`, `terraform-aci-l3-outside`.
- This module's `SCOPE.md` — the cross-module contract.

---

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
