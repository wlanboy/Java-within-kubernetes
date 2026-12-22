# chart-keda – Helm-Befehle

Kommando-Referenz für das Chart [chart-keda/](chart-keda/) (hello-world-keda mit KEDA `ScaledObject`).
Alle Beispiele nehmen Release-Name `hello-world` und Namespace `default` an – bei Bedarf anpassen.

Dieses Chart ist die KEDA-Variante zu [chart-hpa/](../chart-hpa/chart-hpa.md). Es skaliert dasselbe
Deployment, nutzt dafür aber ein KEDA-`ScaledObject` statt eines `HorizontalPodAutoscaler` plus Prometheus
Adapter. Der Hintergrund dazu steht in [chart-hpa.md](../chart-hpa/chart-hpa.md); die Unterschiede fasst der
nächste Abschnitt zusammen.

## Warum KEDA statt Prometheus Adapter

Die Maintainer des [Prometheus Adapter](https://github.com/kubernetes-sigs/prometheus-adapter) haben
angekündigt, das Projekt künftig abzukündigen, und verweisen für Custom-Metric-Autoscaling auf KEDA
(Issue [#701](https://github.com/kubernetes-sigs/prometheus-adapter/issues/701)). Für dieses Setup bringt
KEDA drei konkrete Vorteile:

- **PromQL direkt im Trigger.** Die Query steht im `ScaledObject` pro Workload (`keda.requestsTrigger.query`),
  nicht in einer cluster-weiten Adapter-ConfigMap mit eigenem Regel-Dialekt.
- **Scale-to-Zero ohne Feature-Gate.** Den Übergang 0↔1 macht der KEDA-Operator selbst. Das Chart braucht
  daher kein `HPAScaleToZero=true` am kube-apiserver, das [chart-hpa](../chart-hpa/chart-hpa.md) voraussetzt.
- **Kein custom.metrics.k8s.io.** Der cluster-weite APIService samt ClusterRole/-Binding entfällt; KEDA fragt
  Prometheus direkt ab.

Für 1 bis `maxReplicaCount` legt KEDA intern einen `HorizontalPodAutoscaler` (`keda-hpa-hello-world-keda`,
`minReplicas: 1`) an. Das `behavior`-Tuning aus `values.yaml` landet in genau diesem HPA.

## Voraussetzung: KEDA installieren

KEDA muss einmal pro Cluster laufen (Operator und Metrics-Apiserver, üblich im Namespace `keda`):

```bash
helm repo add kedacore https://kedacore.github.io/charts
helm repo update
helm install keda kedacore/keda --namespace keda --create-namespace
```

Prüfen, dass die CRD und die Pods da sind:

```bash
kubectl get crd scaledobjects.keda.sh
kubectl get pods -n keda
```

## Vorbereitung

```bash
helm lint chart-keda
helm template hello-world chart-keda
```

## Install

Namespace mit Istio-Sidecar-Injection anlegen (falls Istio genutzt wird):

```bash
kubectl create namespace default
kubectl label namespace default istio-injection=enabled
```

```bash
helm install hello-world chart-keda \
  --namespace default \
  --create-namespace

helm status hello-world --namespace default
```

Mit angepassten Werten (z. B. Image-Tag, Skalierungsgrenzen, Prometheus-Adresse):

```bash
helm install hello-world chart-keda \
  --namespace default \
  --create-namespace \
  --set image.tag=1.0.0 \
  --set keda.minReplicaCount=1 \
  --set keda.maxReplicaCount=8 \
  --set keda.requestsTrigger.serverAddress=http://prometheus.monitoring.svc.cluster.local:9090
```

Oder mit eigener Values-Datei:

```bash
helm install hello-world chart-keda -f my-values.yaml --namespace default
```

## Upgrade

```bash
helm upgrade hello-world chart-keda --namespace default
```

Install-or-upgrade in einem Schritt (praktisch für CI/CD):

```bash
helm upgrade --install hello-world chart-keda --namespace default
```

Vor dem Upgrade die Diffs prüfen (benötigt Plugin `helm-diff`):

```bash
helm diff upgrade hello-world chart-keda --namespace default
```

Nach dem Upgrade den Rollout-Status prüfen:

```bash
kubectl rollout status -n default deployment/hello-world-keda
```

## Prometheus-Query anpassen

`keda.requestsTrigger.query` ist auf die Istio-Standardmetrik `istio_requests_total` am
`istio-ingressgateway` zugeschnitten. Gemessen wird am Gateway (`reporter="source"`), nicht an den App-Pods,
damit die Zeitreihe auch bei 0 laufenden Pods existiert und KEDA aus 0 wieder hochskalieren kann.

Die Label-Namen (`destination_service_name`, `reporter`) und `keda.requestsTrigger.serverAddress` hängen von
der eigenen Istio- und Prometheus-Installation ab. Die Query vor dem Scharfschalten direkt gegen Prometheus
prüfen:

```bash
kubectl -n monitoring port-forward svc/prometheus 9090:9090
curl -s 'http://localhost:9090/api/v1/query' \
  --data-urlencode 'query=sum(rate(istio_requests_total{destination_service_name="hello-world-keda",reporter="source"}[1m]))'
```

Liefert die Query keinen Wert, bleibt das `ScaledObject` auf `minReplicaCount` stehen. `metricType:
AverageValue` heißt: KEDA teilt den Query-Wert durch die aktuelle Replica-Zahl und vergleicht gegen
`keda.requestsTrigger.threshold`. Die Query gibt also die **Gesamt**-Rate zurück, nicht schon pro Pod.

## Lasttest (Skalierung testen)

[lasttest.sh](lasttest.sh) startet mehrere kurzlebige Pods im Cluster, die den Service über das Gateway
parallel mit Requests bombardieren, und räumt sie danach automatisch wieder auf:

```bash
./chart-keda/lasttest.sh -n default -s hello-world-keda -c 10 -d 60
```

Parallel dazu in einem zweiten Terminal die Skalierung beobachten:

```bash
kubectl get scaledobject -n default hello-world-keda
kubectl get hpa -n default keda-hpa-hello-world-keda -w
kubectl top pods -n default -l app=hello-world-keda
```

Der von KEDA angelegte HPA zeigt den Metrikwert relativ zum Target (`<current>/<target>`). Den rohen Wert,
den KEDA aus Prometheus liest, prüft man über die Prometheus-Query oben.

Die `SuccessfulRescale`-Events des HPA zeigen, wann und wie oft tatsächlich skaliert wurde:

```bash
kubectl get events -n default \
  --field-selector involvedObject.name=keda-hpa-hello-world-keda,involvedObject.kind=HorizontalPodAutoscaler,reason=SuccessfulRescale \
  --sort-by='.lastTimestamp'
```

Die Stopwatch-Snippets für Scale-up- und Scale-down-Dauer sowie die Deutung der Pod-Events gelten unverändert
aus [chart-hpa.md](../chart-hpa/chart-hpa.md). In der Melde-Kette unterscheidet sich die Metrik-Pipeline. Sie
läuft hier über das KEDA-`pollingInterval` (Default im Chart 15s) und die Prometheus-`scrape_interval`, nicht über
`--metrics-relist-interval` und `rate(...[1m])` des Prometheus Adapter. Das Herunterskalieren auf 0 steuert
`keda.cooldownPeriod`.

## Zugriff über das Istio Gateway

Wenn `istio.gateway.enabled=true` ist (Default), wird der Service über das bestehende `istio-ingressgateway`
per `Gateway`/`VirtualService` unter den Hosts `hello-world.local` und `hello-world.gmk.lan` erreichbar
gemacht (siehe `istio.gateway.hosts`).

Request per curl mit gesetztem Host-Header (kein DNS-Eintrag nötig):

```bash
curl -H "Host: hello-world.local" "http://localhost:80/hello"
```

Mit funktionierendem DNS reicht auch:

```bash
curl "http://hello-world.gmk.lan/hello"
```

Alternativ per Port-Forward auf das Gateway, falls keine externe LoadBalancer-IP vorhanden ist:

```bash
kubectl -n istio-ingress port-forward svc/istio-ingressgateway 8080:80
curl -H "Host: hello-world.local" "http://localhost:8080/hello"
```

Das erzeugt `istio_requests_total` am Gateway und dient so, auch ohne laufende App-Pods, als Quelle für das
KEDA-Scale-to-Zero.

## Status & Debugging

```bash
helm status hello-world --namespace default
helm get values hello-world --namespace default

kubectl get pods,deploy,scaledobject,hpa,pdb -n default -l app=hello-world-keda
kubectl describe scaledobject -n default hello-world-keda
kubectl get hpa -n default keda-hpa-hello-world-keda -w
```

Die `Conditions` im `ScaledObject` (`kubectl describe`) zeigen, ob KEDA den Trigger erreicht und ob das
`ScaledObject` aktiv ist (`Active`/`Ready`). Steht `Ready` auf `False`, fehlt meist KEDA selbst oder die
Prometheus-Adresse stimmt nicht.

## Rollback

```bash
helm history hello-world --namespace default
helm rollback hello-world <REVISION> --namespace default
```

## Uninstall

```bash
helm uninstall hello-world --namespace default
```

Prüfen, dass alle Ressourcen weg sind:

```bash
kubectl get all,scaledobject,hpa,pdb,configmap -n default -l app=hello-world-keda
```

Den von KEDA angelegten HPA räumt der Operator beim Löschen des `ScaledObject` selbst mit ab.
