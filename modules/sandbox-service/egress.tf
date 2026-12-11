# Loop runs in the main AKS cluster, so the forward-proxy load balancer that
# the AWS module owns is a Service of the braintrust Helm chart here
# (loop-runtime-egress-service.yaml). It claims this static IP in the
# data-plane subnet.
check "loop_egress_gateway_ip_in_data_plane" {
  assert {
    condition = anytrue([
      for cidr in var.data_plane_subnet_cidrs :
      cidrhost("${var.loop_egress_gateway_ip}/${split("/", cidr)[1]}", 0) == cidrhost(cidr, 0)
    ])
    error_message = "loop_egress_gateway_ip should be inside one of data_plane_subnet_cidrs so the main cluster's internal load balancer can claim it."
  }
}
