# ipt_server/kube

Deploys the `garuda_ipt` + `garuda_pdns` stack as one multi-container
Kubernetes Deployment. FRR sidecar is injected by the garuda MAP at admission.

This module replaces the docker-compose stack previously rendered by the
ipt_server Ansible role. The container contract (env vars and capabilities)
is preserved; only the runtime plane shifts to Kubernetes.

## Inputs

| Variable | Required | Description |
|---|---|---|
| `oci_prefix` | yes | Registry namespace without scheme or trailing slash, e.g. `ghcr.io/garuda-tunnel`. Selects the chart (`oci://<oci_prefix>/charts`) and, when the matching image variable is empty, the images (`<oci_prefix>/garuda-ipt-server:<chart_version>`, `<oci_prefix>/garuda-powerdns:<chart_version>`). No default: a forgotten pass-through fails instead of silently using a public registry. |
| `chart_version` | no | Pinned OCI chart version, exact semver. Default `"1.4.4"`, bumped in lockstep with `Chart.yaml` by the release. Pin it together with the module `?ref=` when upgrading. |
| `namespace` | yes | Existing namespace, typically `module.garuda_k8s_hub.namespace`. |
| `name` | no | Deployment name. Default `ipt-server`. |
| `ipt_server_image` | no  | Full image reference for the `garuda_ipt` container, e.g. a digest pin. Default empty → `<oci_prefix>/garuda-ipt-server:<chart_version>`. A non-empty value wins over the image derived from `oci_prefix`. |
| `powerdns_image`   | no  | Full image reference for the powerdns recursor container, e.g. a digest pin. Default empty → `<oci_prefix>/garuda-powerdns:<chart_version>`. A non-empty value wins over the image derived from `oci_prefix`. |
| `powerdns_extra_config` | no | Raw PowerDNS Recursor YAML drop-in (e.g. `forward_zones_recurse`, `dnssec.negative_trustanchors`). Default `""` ⇒ no drop-in. |
| `frr_image` | no (deprecated) | DEPRECATED: frr-sidecar is now MAP-injected. Inert; kept to avoid breaking callers. |
| `routes` | no | Route configuration list (`IPT_ROUTES_JSON`). |
| `pbr_interfaces` | no | Backbone-side PBR interfaces (`IPT_INTERFACES_JSON`). Default `["backbone"]`. |
| `nic_attach` | no | Multus secondary interfaces. Default `["backbone"]`. |
| `clean_conntrack` | no | `IPT_CLEAN_CONNTRACK`. Default `false`. |
| `domain_route_ttl` | no | `IPT_DOMAIN_ROUTE_TTL`. Default `300`. |
| `pinning_egress` | no | `IPT_PINNING_EGRESS_JSON`. Default `{}`. |
| `pinning_ttl` | no | `IPT_PINNING_TTL`. Default `86400`. |
| `pinning_api_port` | no | `IPT_PINNING_API_PORT`. Default `80`. |
| `mtu_policy` | yes | Site MTU/MSS policy: either `site_mtu`, or both `effective_mtu` and `fixed_mss`. |
| `labels` | no | Extra metadata labels merged into deployment labels. |
| `annotations` | no | Pod-template annotations (e.g. from `garuda_guest.annotations`). |
| `configmaps` | no | Extra ConfigMaps to create before pod admission (`map(map(string))`). From `garuda_guest.configmaps`. |
| `ospf` | no | Structured OSPF intent: `router_id`, `interfaces`. Kept for back-compat; FRR sidecar is MAP-injected. |

### `ospf` object

| Field | Required | Description |
|---|---|---|
| `router_id` | yes | IPv4-formatted OSPF router-id. |
| `interfaces` | yes | OSPF-participating interfaces. Typically `["backbone"]`. |

## Outputs

| Output | Description |
|---|---|
| `deployment_name` | Equals `var.name`. |

## Providers

```hcl
module "ipt_server_kube" {
  source = "../../../modules/ipt_server/kube"

  providers = {
    helm       = helm.hub
    kubernetes = kubernetes.hub
  }

  # Public surface; root stacks pass their own registry namespace here.
  oci_prefix = "ghcr.io/garuda-tunnel"

  namespace        = module.garuda_k8s_hub.namespace
  ipt_server_image = var.ipt_server_image
  powerdns_image   = var.ipt_powerdns_image
  routes           = local.ipt_routes
  pbr_interfaces   = ["backbone"]
  nic_attach       = ["backbone"]

  ospf = {
    router_id  = "198.51.100.99"
    interfaces = ["backbone"]
  }
}
```

## Upgrading to the registry-selected module (breaking)

`oci_prefix` is a new required input and there is no default. The module used to
hardcode the public registry for the chart and (with an empty `ipt_server_image`
/ `powerdns_image`) let the chart fall back to the public image. Both now follow
the prefix.

- Pass the namespace that serves your chart and images. For the public surface:
  `oci_prefix = "ghcr.io/garuda-tunnel"` — this resolves to the same chart
  (`oci://ghcr.io/garuda-tunnel/charts`) and the same image tags
  (`ghcr.io/garuda-tunnel/garuda-ipt-server:<chart_version>`,
  `ghcr.io/garuda-tunnel/garuda-powerdns:<chart_version>`) as before.
- A root stack that forgets the input fails on `validate`/`plan` with
  `The argument "oci_prefix" is required` (`tofu init` alone does not report
  it); `TF_VAR_oci_prefix` in the environment does not satisfy a module input.
- With empty image variables the rendered values now always carry
  `images.iptServer` and `images.powerdns`. Each explicit override still wins on
  its own. The chart's plain Helm defaults are unchanged and public.

## What this module does NOT do

- It does not own the ipt_server Python application logic. The image
  contract (env vars and capabilities) is preserved; this module only
  re-packages how that image is delivered.
- It does not install Multus. See `modules/garuda_k8s` for that.
- It does not generate routes from higher-level topology. Callers
  compute `routes` and `pbr_interfaces` upstream (mini-site `locals.tf`).

## Mapping from the Ansible role

| Ansible variable | Module input |
|---|---|
| `ipt_routes` | `routes` |
| `ipt_interfaces` | `pbr_interfaces` |
| `ipt_nic_attach` | `nic_attach` |
| `ipt_clean_conntrack` | `clean_conntrack` |
| `ipt_domain_route_ttl` | `domain_route_ttl` |
| `ipt_pinning_egress` | `pinning_egress` |
| `ipt_pinning_ttl` | `pinning_ttl` |
| `ipt_pinning_api_port` | `pinning_api_port` |
| `ipt_server_image` | `ipt_server_image` |
| `ipt_powerdns_image` | `powerdns_image` |
| `ipt_server_labels` | `labels` |
