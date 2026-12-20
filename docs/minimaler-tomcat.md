# Minimaler Tomcat

Tomcat bleibt bewusst (kein Jetty). `spring-boot-starter-webmvc` zieht über
`spring-boot-starter-tomcat-runtime` neben `tomcat-embed-core` auch `tomcat-embed-websocket` und
`tomcat-embed-el` mit. Beide sind in der [pom.xml](../service/pom.xml) ausgeschlossen:

- **WebSocket**: Spring Boot konfiguriert WebSocket nur `@ConditionalOnClass`, ohne das JAR
  passiert nichts. Wieder aufnehmen, sobald der Service WebSockets nutzt.
- **EL** (Expression Language): braucht nur JSP und Bean Validation (Hibernate Validator
  formatiert damit Fehlermeldungen). **Wieder aufnehmen, sobald `spring-boot-starter-validation`
  dazukommt.**

Prüfen:

```bash
cd service && ./mvnw dependency:tree -Dincludes=org.apache.tomcat.embed:*
```

Der Gewinn liegt bei einigen MB und etwas weniger Klassen beim Start.

Zurück zur [Übersicht](../readme.md).
