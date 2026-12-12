mock_provider "helm" {}
mock_provider "kubernetes" {}

variables {
  oci_prefix       = "ghcr.io/garuda-tunnel"
  namespace        = "garuda"
  name             = "ipt-server"
  ipt_server_image = "ghcr.io/alexmkx/garuda-ipt-server:latest"
  powerdns_image   = "ghcr.io/alexmkx/garuda-powerdns:latest"
  frr_image        = "ghcr.io/alexmkx/garuda-frr-sidecar:latest"
  routes = [
    {
      route = [{ gw = "192.0.2.130" }, { dev = "border" }]
      rules = [".*", "0.0.0.0/0"]
    }
  ]
  pbr_interfaces = ["backbone"]
  ospf = {
    router_id  = "198.51.100.99"
    interfaces = ["backbone"]
  }
  mtu_policy = {
    site_mtu = 1330
  }
}

run "chart_resolves_from_oci" {
  command = plan

  assert {
    condition     = helm_release.ipt_server.repository == "oci://ghcr.io/garuda-tunnel/charts"
    error_message = "helm_release.repository must be the garuda OCI charts registry"
  }
  assert {
    condition     = helm_release.ipt_server.chart == "ipt-server"
    error_message = "helm_release.chart must be the OCI chart name 'ipt-server'"
  }
  assert {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+$", helm_release.ipt_server.version))
    error_message = "helm_release.version must be an exact semver from var.chart_version"
  }
  assert {
    condition     = helm_release.ipt_server.timeout == 600
    error_message = "helm_release.timeout must leave room for cold image pulls"
  }
}

run "values_include_routes_and_python_pbr_interfaces" {
  command = plan

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"pbrInterfaces\":")
    error_message = "rendered values must include pbrInterfaces"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"rules\":")
    error_message = "rendered values must include route rules"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "- \"backbone\"")
    error_message = "rendered values must include backbone in pbrInterfaces"
  }
}

run "values_include_images_and_defaults" {
  command = plan

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"iptServer\": \"ghcr.io/alexmkx/garuda-ipt-server:latest\"")
    error_message = "rendered values must include images.iptServer"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"powerdns\": \"ghcr.io/alexmkx/garuda-powerdns:latest\"")
    error_message = "rendered values must include images.powerdns"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"pinningTtl\": 86400")
    error_message = "default pinningTtl must be 86400"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"pinningApiPort\": 80")
    error_message = "default pinningApiPort must be 80"
  }
}

run "nic_attach_default_is_backbone_only" {
  command = plan

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "- \"backbone\"")
    error_message = "default nic_attach must include backbone for PBR/OSPF/pinning runtime"
  }

  assert {
    condition     = !strcontains(helm_release.ipt_server.values[0], "- \"border\"")
    error_message = "default nic_attach must NOT include border (egress moved to border_router)"
  }
}

run "ospf_set_propagates_router_id_and_interfaces" {
  command = plan

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"router_id\": \"198.51.100.99\"")
    error_message = "rendered values must contain ospf.router_id"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "- \"backbone\"")
    error_message = "rendered values must contain ospf.interfaces entry"
  }
}

run "default_ospf_null_skips_frr" {
  command = plan

  variables {
    ospf = null
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"ospf\": null")
    error_message = "rendered values must contain 'ospf: null' when ospf is unset"
  }
}

run "output_deployment_name" {
  command = plan

  assert {
    condition     = output.deployment_name == "ipt-server"
    error_message = "output.deployment_name must equal var.name"
  }
}

run "reject_empty_pbr_interfaces" {
  command = plan

  variables {
    pbr_interfaces = []
  }

  expect_failures = [var.pbr_interfaces]
}

run "reject_empty_nic_attach" {
  command = plan

  variables {
    nic_attach = []
  }

  expect_failures = [var.nic_attach]
}

run "reject_invalid_ospf_router_id" {
  command = plan

  variables {
    ospf = {
      router_id  = "not-an-ip"
      interfaces = ["backbone"]
    }
  }

  expect_failures = [var.ospf]
}

run "empty_image_vars_select_registry_images" {
  # With both overrides empty the module names each image itself from
  # oci_prefix and chart_version (the same references the chart defaults to
  # for the public namespace), so a non-public prefix can never fall back to ghcr.
  command = plan

  variables {
    ipt_server_image = ""
    powerdns_image   = ""
  }

  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.iptServer == "ghcr.io/garuda-tunnel/garuda-ipt-server:${var.chart_version}"
    error_message = "with empty ipt_server_image, images.iptServer must be <oci_prefix>/garuda-ipt-server:<chart_version>"
  }

  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.powerdns == "ghcr.io/garuda-tunnel/garuda-powerdns:${var.chart_version}"
    error_message = "with empty powerdns_image, images.powerdns must be <oci_prefix>/garuda-powerdns:<chart_version>"
  }

  assert {
    condition     = !strcontains(helm_release.ipt_server.values[0], "\"frr\":")
    error_message = "empty frr_image must omit frr key"
  }
}

run "nonempty_image_vars_override" {
  command = plan

  variables {
    ipt_server_image = "ghcr.io/garuda-tunnel/garuda-ipt-server@sha256:1111111111111111111111111111111111111111111111111111111111111111"
    powerdns_image   = "ghcr.io/garuda-tunnel/garuda-powerdns@sha256:2222222222222222222222222222222222222222222222222222222222222222"
    frr_image        = ""
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "garuda-ipt-server@sha256:1111111111111111111111111111111111111111111111111111111111111111")
    error_message = "nonempty ipt_server_image must appear in rendered values"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "garuda-powerdns@sha256:2222222222222222222222222222222222222222222222222222222222222222")
    error_message = "nonempty powerdns_image must appear in rendered values"
  }

  assert {
    condition     = !strcontains(helm_release.ipt_server.values[0], "\"frr\":")
    error_message = "empty frr_image must omit frr key"
  }
}

# The selected namespace drives the chart lookup and BOTH images, so an internal
# deployment cannot pull the chart from one registry and an image from another.
run "selected_registry" {
  command = plan

  variables {
    oci_prefix       = "registry.example.net/garuda/registry"
    ipt_server_image = ""
    powerdns_image   = ""
  }

  assert {
    condition     = helm_release.ipt_server.repository == "oci://registry.example.net/garuda/registry/charts"
    error_message = "Chart lookup must use the selected namespace."
  }
  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.iptServer == "registry.example.net/garuda/registry/garuda-ipt-server:${var.chart_version}"
    error_message = "An empty ipt_server_image must not fall back to the public image."
  }
  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.powerdns == "registry.example.net/garuda/registry/garuda-powerdns:${var.chart_version}"
    error_message = "An empty powerdns_image must not fall back to the public image."
  }
  assert {
    condition     = !strcontains(helm_release.ipt_server.values[0], "ghcr.io")
    error_message = "No public registry reference may remain in the rendered values."
  }
}

# Each explicit override wins on its own; the other image still follows oci_prefix.
run "explicit_image_overrides_selected_registry" {
  command = plan

  variables {
    oci_prefix       = "registry.example.net/garuda/registry"
    ipt_server_image = "registry.example.net/other/garuda-ipt-server@sha256:1111111111111111111111111111111111111111111111111111111111111111"
    powerdns_image   = ""
  }

  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.iptServer == "registry.example.net/other/garuda-ipt-server@sha256:1111111111111111111111111111111111111111111111111111111111111111"
    error_message = "A non-empty ipt_server_image must win over the image derived from oci_prefix."
  }
  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.powerdns == "registry.example.net/garuda/registry/garuda-powerdns:${var.chart_version}"
    error_message = "An empty powerdns_image must still follow oci_prefix next to an overridden ipt_server_image."
  }
  assert {
    condition     = helm_release.ipt_server.repository == "oci://registry.example.net/garuda/registry/charts"
    error_message = "The chart lookup must still follow oci_prefix when an image is overridden."
  }
}

run "explicit_powerdns_image_overrides_selected_registry" {
  command = plan

  variables {
    oci_prefix       = "registry.example.net/garuda/registry"
    ipt_server_image = ""
    powerdns_image   = "registry.example.net/other/garuda-powerdns@sha256:2222222222222222222222222222222222222222222222222222222222222222"
  }

  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.powerdns == "registry.example.net/other/garuda-powerdns@sha256:2222222222222222222222222222222222222222222222222222222222222222"
    error_message = "A non-empty powerdns_image must win over the image derived from oci_prefix."
  }
  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.iptServer == "registry.example.net/garuda/registry/garuda-ipt-server:${var.chart_version}"
    error_message = "An empty ipt_server_image must still follow oci_prefix next to an overridden powerdns_image."
  }
}

# oci_prefix is a bare registry namespace: a scheme or a trailing slash would
# yield oci://oci://... or a double slash in the chart and image references.
run "oci_prefix_empty_rejected" {
  command = plan

  variables {
    oci_prefix = ""
  }

  expect_failures = [var.oci_prefix]
}

run "oci_prefix_with_scheme_rejected" {
  command = plan

  variables {
    oci_prefix = "oci://ghcr.io/garuda-tunnel"
  }

  expect_failures = [var.oci_prefix]
}

run "oci_prefix_trailing_slash_rejected" {
  command = plan

  variables {
    oci_prefix = "ghcr.io/garuda-tunnel/"
  }

  expect_failures = [var.oci_prefix]
}

run "mtu_policy_site_mtu_derives_values" {
  command = plan

  variables {
    mtu_policy = {
      site_mtu = 1330
    }
  }

  assert {
    condition     = local.effective_mtu == 1330
    error_message = "site_mtu must derive effective_mtu 1330"
  }

  assert {
    condition     = local.fixed_mss == 1290
    error_message = "site_mtu 1330 must derive fixed_mss 1290"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"fixedMss\": 1290")
    error_message = "site_mtu 1330 must render mtuPolicy.fixedMss: 1290 in helm values"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"mssClampEnabled\": true")
    error_message = "default mss_clamp_enabled must render mtuPolicy.mssClampEnabled: true"
  }
}

run "mtu_policy_explicit_override_honors_values" {
  # explicit override: effective_mtu=1380, fixed_mss=1340 must pass through unchanged.
  command = plan

  variables {
    mtu_policy = {
      effective_mtu = 1380
      fixed_mss     = 1340
    }
  }

  assert {
    condition     = local.effective_mtu == 1380
    error_message = "explicit effective_mtu=1380 must be honored"
  }

  assert {
    condition     = local.fixed_mss == 1340
    error_message = "explicit fixed_mss=1340 must be honored"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"fixedMss\": 1340")
    error_message = "explicit fixed_mss=1340 must render mtuPolicy.fixedMss: 1340 in helm values"
  }
}

run "mtu_policy_reject_xor_violation" {
  # Passing both site_mtu and effective_mtu violates the XOR constraint.
  command = plan

  variables {
    mtu_policy = {
      site_mtu      = 1330
      effective_mtu = 1280
    }
  }

  expect_failures = [var.mtu_policy]
}

run "passthrough_annotations_labels_configmaps" {
  command = plan
  variables {
    annotations = { "net.garuda-tunnel/router-id" = "10.130.30.1" }
    labels      = { "net.garuda-tunnel/profile" = "transit-provider" }
    configmaps  = { "ipt-frr-extra" = { "extra.conf" = "ip forwarding" } }
  }
  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"net.garuda-tunnel/router-id\": \"10.130.30.1\"")
    error_message = "podAnnotations must carry the injected router-id value"
  }
  assert {
    condition     = length(kubernetes_config_map.garuda_extra) == 1 && contains(keys(kubernetes_config_map.garuda_extra), "ipt-frr-extra")
    error_message = "one ConfigMap must be planned per configmaps entry, keyed by CM name"
  }
}

run "mixed_image_vars_partial_override" {
  command = plan

  variables {
    ipt_server_image = "ghcr.io/garuda-tunnel/garuda-ipt-server@sha256:3333333333333333333333333333333333333333333333333333333333333333"
    powerdns_image   = ""
  }

  # Only iptServer is overridden; powerdns follows oci_prefix and frr is omitted.
  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "garuda-ipt-server@sha256:3333333333333333333333333333333333333333333333333333333333333333")
    error_message = "non-empty ipt_server_image must appear under images.iptServer"
  }

  assert {
    condition     = yamldecode(helm_release.ipt_server.values[0]).images.powerdns == "ghcr.io/garuda-tunnel/garuda-powerdns:${var.chart_version}"
    error_message = "with empty powerdns_image, images.powerdns must be <oci_prefix>/garuda-powerdns:<chart_version>"
  }

  assert {
    condition     = !strcontains(helm_release.ipt_server.values[0], "\"frr\":")
    error_message = "with empty frr_image, the frr key must be omitted"
  }
}

run "powerdns_extra_config_default_passes_nothing" {
  command = plan

  assert {
    condition     = !strcontains(helm_release.ipt_server.values[0], "extraConfig")
    error_message = "empty powerdns_extra_config must not pass powerdns.extraConfig so an older chart (no powerdns key in schema) still validates on module ?ref bump"
  }
}

run "powerdns_extra_config_set_passes_through_verbatim" {
  command = plan

  variables {
    powerdns_extra_config = "recursor:\n  forward_zones_recurse:\n    - zone: stand.example.net\n      forwarders:\n        - 192.0.2.53:53\n"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"powerdns\":")
    error_message = "set powerdns_extra_config must render a powerdns key in helm values"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "\"extraConfig\": |")
    error_message = "powerdns_extra_config must reach the chart as a powerdns.extraConfig literal block"
  }

  assert {
    condition     = strcontains(helm_release.ipt_server.values[0], "- zone: stand.example.net") && strcontains(helm_release.ipt_server.values[0], "- 192.0.2.53:53")
    error_message = "powerdns_extra_config must reach the chart verbatim (zone and RFC5737 forwarder preserved)"
  }
}
