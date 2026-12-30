"""Check ordering in Terraform's dependency graph without Azure credentials."""
import re
import subprocess

# Edges point from a dependent resource to its prerequisite.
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


prefix = "module.database."
config = prefix + "azurerm_postgresql_flexible_server_configuration."
for dependent, prerequisite in [
    (config + "allow_extensions", prefix + "azurerm_private_endpoint_application_security_group_association.main_db_endpoint"),
    (config + "extensions", config + "allow_extensions"),
    (config + "pg_cron_db", config + "extensions"),
    (config + "pg_cron_db", prefix + "azurerm_postgresql_flexible_server_database.main"),
    (prefix + "azurerm_key_vault_secret.postgres_connection_string", config + "pg_cron_db"),
]:
    if not depends_on(dependent, prerequisite):
        raise SystemExit(f"Missing initialization dependency: {dependent} -> {prerequisite}")
print("PostgreSQL initialization ordering passed")
