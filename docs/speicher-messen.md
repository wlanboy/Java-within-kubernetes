# Speicher messen

Das Runtime-Image ist ein JRE ohne `jcmd`. Für eine Messung im Pod
`-XX:NativeMemoryTracking=summary` per `--set javaOpts=...` ergänzen (1–2 % Overhead) und einen
JDK-Container als Ephemeral Container anhängen.

Der Debug-Container muss mit **derselben UID und GID** (185:0) laufen wie die JVM, sonst
verweigert der Kernel den Zugriff auf den Attach-Socket unter `/proc/1/root/tmp`.
`kubectl debug --profile=restricted` setzt nur die UID, deshalb die `--custom`-Datei:

```bash
cat > nmt-debug.json <<'EOF'
{"securityContext":{"runAsUser":185,"runAsGroup":0,"runAsNonRoot":true,"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}}}
EOF

POD=$(kubectl get pod -n <namespace> -l app=hello-world -o jsonpath='{.items[0].metadata.name}')

kubectl debug -n <namespace> $POD --image=registry.access.redhat.com/ubi10/openjdk-25:latest \
  --target=hello-world --profile=restricted --custom=nmt-debug.json \
  -c nmt -- sleep 3600

# JVM ist PID 1 im Container
kubectl exec -n <namespace> $POD -c nmt -- jcmd 1 VM.native_memory summary scale=MB
kubectl exec -n <namespace> $POD -c nmt -- jcmd 1 GC.heap_info

# Tatsächlicher Container-Verbrauch (das, was das Memory-Limit und der OOM-Killer sehen)
kubectl exec -n <namespace> $POD -c hello-world -- cat /sys/fs/cgroup/memory.current /sys/fs/cgroup/memory.peak
```

Die JDK-Version des Debug-Images muss zur JVM passen (25).

NMT „committed“ ist nicht der reale Verbrauch, denn Linux belegt Speicherseiten erst beim ersten
Schreiben. Für Requests und Limits zählt `memory.peak`. Bei der ersten Messung mit
`InitialRAMPercentage=70` zeigte NMT 440 MB committed, real belegt waren ~200 MiB.

[check.py](../check.py) und [manifests/check.sh](../manifests/check.sh) lesen CPU, Speicher,
effektive JVM-Flags und Startzeit eines laufenden Pods aus.

Zurück zur [Übersicht](../readme.md).
