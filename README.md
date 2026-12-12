# garuda-router

Terraform module + Helm chart + images for the IPT Server (PBR + nftables router with optional self-service pinning portal) in the Garuda topology.

## Name mapping

This repo is **garuda-router** (the planned rename of the legacy `ipt_server`
component). To avoid a gratuitous breaking rename, the chart, images, and
Terraform inputs keep their original names:

- TF module: `kube/` — consume via `git::https://github.com/garuda-tunnel/router.git//kube?ref=vX.Y.Z`.
  It requires `oci_prefix`, the registry namespace that serves the chart and both images;
  see `kube/README.md`.
- Helm chart: `oci://ghcr.io/garuda-tunnel/charts/ipt-server` (published per release as `X.Y.Z`).
- Images: `ghcr.io/garuda-tunnel/garuda-ipt-server` and `ghcr.io/garuda-tunnel/garuda-powerdns`
  (published per release as `X.Y.Z` and `vX.Y.Z`).
- Module inputs and Helm value keys use `ipt_server`/`iptServer`.

See `kube/README.md` for module inputs/outputs.
