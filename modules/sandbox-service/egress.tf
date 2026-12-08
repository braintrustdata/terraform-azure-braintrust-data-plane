# On AWS this module owns a private NLB in front of Loop's forward proxy
# (TCP 4002). On Azure, Loop runs in the main AKS cluster, so the equivalent is
# an internal LoadBalancer Service created by the main Helm release with this
# static IP:
#
#   service.beta.kubernetes.io/azure-load-balancer-internal: "true"
#   service.beta.kubernetes.io/azure-load-balancer-ipv4: <loop_egress_gateway_ip>
#
# TODO: add that Service to the braintrust Helm chart (loopRuntime.sandbox
# egress gateway) and restrict loadBalancerSourceRanges to nodes_subnet_cidr.

locals {
  loop_egress_gateway_url = "http://${var.loop_egress_gateway_ip}:4002"
}

check "loop_egress_gateway_ip_in_data_plane" {
  assert {
    condition = anytrue([
      for cidr in var.data_plane_subnet_cidrs :
      cidrhost("${var.loop_egress_gateway_ip}/${split("/", cidr)[1]}", 0) == cidrhost(cidr, 0)
    ])
    error_message = "loop_egress_gateway_ip should be inside one of data_plane_subnet_cidrs so the main cluster's internal load balancer can claim it."
  }
}
