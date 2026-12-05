"""Architecture diagram - request path, secrets & operations on Azure.

Render: make diagrams   (output: docs/diagrams/architecture.png)
Library: https://diagrams.mingrammer.com
"""

from diagrams import Cluster, Diagram, Edge
from diagrams.azure.compute import VMLinux
from diagrams.azure.database import DatabaseForPostgresqlServers
from diagrams.azure.identity import ManagedIdentities
from diagrams.azure.monitor import LogAnalyticsWorkspaces
from diagrams.azure.networking import Bastions, NetworkSecurityGroups
from diagrams.azure.security import KeyVaults
from diagrams.onprem.client import Users
from diagrams.onprem.network import Caddy
from diagrams.onprem.vcs import Github
from diagrams.programming.language import Nodejs

GRAPH = {
    "fontsize": "20",
    "fontname": "Helvetica-Bold",
    "labelloc": "t",
    "pad": "0.3",
    "nodesep": "0.6",
    "ranksep": "0.8",
    "bgcolor": "white",
}
NODE = {"fontsize": "13", "fontname": "Helvetica"}
REQUEST = {"color": "#1f6feb", "penwidth": "2.5"}
CONTROL = {"color": "#8b949e", "style": "dashed", "penwidth": "1.5"}

with Diagram(
    "",
    filename="docs/diagrams/architecture",
    outformat="png",
    show=False,
    direction="LR",
    graph_attr=GRAPH,
    node_attr=NODE,
):
    users = Users("Users")
    github = Github("GitHub Actions\n(OIDC)")

    with Cluster("Azure · rg-startup-prod"):
        nsg = NetworkSecurityGroups("NSG\n443 only")

        with Cluster("VNet"):
            with Cluster("VM · Ubuntu · Docker Compose"):
                caddy = Caddy("Caddy\nHTTPS")
                web = Nodejs("web")
                api = Nodejs("api")
                vm = VMLinux("run-command\n(deploy)")

            db = DatabaseForPostgresqlServers("PostgreSQL\nprivate")
            bastion = Bastions("Bastion Developer\n(break-glass)")

        identity = ManagedIdentities("VM identity")
        vault = KeyVaults("Key Vault\n(DB password)")

    logs = LogAnalyticsWorkspaces("Log Analytics\n(global) · alerts")

    # Request path - one straight line
    users >> Edge(**REQUEST) >> nsg >> Edge(**REQUEST) >> caddy >> Edge(**REQUEST) >> web
    web >> Edge(**REQUEST) >> api >> Edge(**REQUEST) >> db

    # Control plane - dashed, don't affect layout
    github >> Edge(constraint="false", **CONTROL) >> vm
    identity >> Edge(constraint="false", **CONTROL) >> vault
    vault >> Edge(constraint="false", **CONTROL) >> api
    bastion >> Edge(constraint="false", **CONTROL) >> vm
    vm >> Edge(constraint="false", **CONTROL) >> logs
