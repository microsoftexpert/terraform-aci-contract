terraform {
  required_version = ">= 1.3.0"

  required_providers {
    aci = {
      source  = "CiscoDevNet/aci"
      version = "~> 2.20"
    }
  }
}

# No provider "aci" {} block, and no credentials or APIC URL in this module. The
# caller configures and authenticates the provider out of band — username +
# password, an X.509 signature (private_key + cert_name), or a login domain — and
# should set insecure = false with proper CA trust in production. This module
# consumes only ACI object inputs (the parent tenant DN and the contract / subject
# / filter-attachment definitions), never provider configuration.
