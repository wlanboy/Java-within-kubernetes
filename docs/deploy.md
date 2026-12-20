# Deploy

```bash
docker build -t wlanboy/helloworld:latest service/
kubectl apply -f manifests/
# oder per Helm
helm upgrade --install hello-world chart/
```

Es gibt drei Varianten mit denselben Einstellungen:

| Verzeichnis | Inhalt |
|---|---|
| [manifests/](../manifests/manifests.md) | rohe Manifeste, 2 Replicas |
| [chart/](../chart/chart.md) | Helm-Chart, 2 Replicas |
| [chart-hpa/](../chart-hpa/chart-hpa.md) | Helm-Chart mit HorizontalPodAutoscaler und Scale-to-Zero |

Änderungen an JVM-Flags, Resources oder der ConfigMap immer in allen drei nachziehen.

Im Cluster baut die Tekton-Pipeline in [tekton/](../tekton/readme.md) das Image mit BuildKit und pusht es.

**Hinweis zum Image-Tag.** [deployment.yaml](../manifests/deployment.yaml) nutzt für dieses
Beispiel-Repo bewusst `:latest` mit `imagePullPolicy: IfNotPresent`, damit man lokal ohne
Versions-Bumps bauen und testen kann. Produktiv gehört dort ein fester Tag (z. B. `1.0.0`) oder
ein Image-Digest hin. Sonst sind Rollouts nicht reproduzierbar, und Nodes behalten ein altes
gecachtes `latest`.

Zurück zur [Übersicht](../readme.md).
