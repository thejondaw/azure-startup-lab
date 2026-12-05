"""Delivery diagram - from commit to production (CI, DevSecOps, run-command deploy).

Render: make diagrams   (output: docs/diagrams/delivery.png)
Library: https://diagrams.mingrammer.com
"""

from diagrams import Cluster, Diagram, Edge
from diagrams.azure.compute import VMLinux
from diagrams.azure.identity import ManagedIdentities
from diagrams.onprem.client import User
from diagrams.onprem.container import Docker
from diagrams.onprem.security import Trivy
from diagrams.onprem.vcs import Github
from diagrams.programming.language import Nodejs

GRAPH = {
    "fontname": "Helvetica-Bold",
    "pad": "0.3",
    "nodesep": "0.5",
    "ranksep": "1.1",
    "bgcolor": "white",
}
NODE = {"fontsize": "13", "fontname": "Helvetica"}
FLOW = {"color": "#1f6feb", "penwidth": "2.5"}

with Diagram(
    "",
    filename="docs/diagrams/delivery",
    outformat="png",
    show=False,
    direction="LR",
    graph_attr=GRAPH,
    node_attr=NODE,
):
    dev = User("Developer")
    pr = Github("Pull request")

    with Cluster("CI · GitHub Actions"):
        tests = Nodejs("Tests")
        scans = Trivy("Security\nscans")
        build = Docker("Build\n+ SBOM")

    registry = Github("GHCR")
    release = Github("Release\nvX.Y.Z")
    oidc = ManagedIdentities("OIDC ->\nmanaged identity")
    vm = VMLinux("VM prod\nrun-command")

    dev >> Edge(**FLOW) >> pr >> Edge(**FLOW) >> tests >> Edge(**FLOW) >> scans >> Edge(**FLOW) >> build
    build >> Edge(**FLOW) >> registry >> Edge(**FLOW) >> release >> Edge(**FLOW) >> oidc >> Edge(**FLOW) >> vm
