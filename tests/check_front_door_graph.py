"""Check that a destroy removes Front Door before the AKS cluster, without Azure credentials."""
import re
import subprocess

# Edges point from a dependent resource to its prerequisite. Terraform destroys
# a dependent before its prerequisites.
graph = subprocess.check_output(["terraform", "graph"], text=True)
edges = {}
for source, target in re.findall(r'"([^"\n]+)" -> "([^"\n]+)"', graph):
    edges.setdefault(source, set()).add(target)


def depends_on(source, target):
    pending, seen = [source], set()
    while pending:
        node = pending.pop()
        if node == target:
            return True
        if node not in seen:
            seen.add(node)
            pending.extend(edges.get(node, ()))
    return False


cluster = "module.k8s.azurerm_kubernetes_cluster.aks"
for dependent in [
    "module.front_door.azurerm_private_link_service.aks_api",
    "module.front_door.azurerm_cdn_frontdoor_origin.api",
]:
    if not depends_on(dependent, cluster):
        raise SystemExit(f"Missing destroy ordering: {dependent} -> {cluster}")
print("Front Door destroy ordering passed")
