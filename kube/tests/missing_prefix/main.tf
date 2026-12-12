# Negative fixture: a root module that calls kube WITHOUT oci_prefix. There is no
# default, so validating this configuration must fail with
# "The argument \"oci_prefix\" is required" instead of selecting a public
# registry. It is a separate root module because the mocking test file cannot
# assert a missing module argument (it is not a checkable object).
terraform {
  required_version = ">= 1.10.0"

  required_providers {
    helm       = { source = "hashicorp/helm", version = ">= 2.13" }
    kubernetes = { source = "hashicorp/kubernetes", version = ">= 2.30" }
  }
}

module "kube" {
  source = "../.."

  namespace = "garuda"
  name      = "ipt-server"
}
