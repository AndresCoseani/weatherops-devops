# WeatherOps

WeatherOps es una API REST de pronósticos simulados para Córdoba, Buenos Aires y Mendoza. El proyecto automatiza la validación del código, la publicación de una imagen Docker, el aprovisionamiento de un clúster Kubernetes de pruebas, el despliegue y la verificación de la aplicación.

El entorno de integración es efímero. GitHub Actions crea el laboratorio en el runner, ejecuta las comprobaciones, conserva las evidencias y elimina los recursos del laboratorio. El mismo entorno se puede reproducir localmente con Docker, Terraform y k3d.

## Arquitectura

```mermaid
flowchart LR
    A["Pull request o push a main"] --> B["check · Tipos, tests, build y SAST"]
    B -->|Push validado a main| C["publish · Imagen en GHCR"]
    C -->|Imagen identificada por digest| D["integration · Terraform y k3d"]
    D --> E["Kubernetes · Despliegue e Ingress"]
    E --> F["HTTP, ZAP pasivo, HPA y monitoreo"]
    F --> G["Evidencias y destrucción del laboratorio"]
```

Traefik aplica las reglas del Ingress y envía las peticiones al Service, que las dirige a los Pods de WeatherOps. Prometheus recolecta las métricas directamente de los Pods listos de la API y Grafana las visualiza. Metrics Server proporciona el uso de CPU que utiliza el escalador horizontal de Pods (HPA).

### Estructura del repositorio

| Ruta | Contenido |
| --- | --- |
| [`src/`](src/) | API Express, datos simulados, métricas y ciclo de vida del servidor. |
| [`tests/`](tests/) | Pruebas HTTP con Vitest y Supertest. |
| [`Dockerfile`](Dockerfile) | Construcción multi-stage de la imagen de ejecución. |
| [`infra/local/`](infra/local/) | Configuración raíz de Terraform, red Docker, variables y lockfile del proveedor. |
| [`infra/modules/k3d/`](infra/modules/k3d/) | Módulo para aprovisionar y eliminar el clúster k3d. |
| [`k8s/`](k8s/) | Namespace, Deployment, Service, Ingress y HPA aplicados con Kustomize. |
| [`monitoring/`](monitoring/) | Despliegue de Prometheus y Grafana, descubrimiento de Pods y dashboard. |
| [`security/`](security/) | Regla de análisis estático de Semgrep y configuración pasiva de ZAP. |
| [`scripts/`](scripts/) | Pruebas de integración, generación de carga, validación de métricas y captura del dashboard. |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | Definición del pipeline de GitHub Actions. |

## Requisitos para reproducir el proyecto

| Herramienta | Versión o requisito | Uso |
| --- | --- | --- |
| Git | Acceso de lectura al repositorio | Obtener el código. |
| Node.js y npm | Node.js `26.15.0` según [`.node-version`](.node-version) | Ejecutar la API y los tests en el equipo. |
| Docker | Motor con contenedores Linux. En Windows se usó Docker Desktop | Construir la imagen, ejecutar el contenedor y alojar k3d. |
| Terraform | Serie `1.17.x`. CI usa `1.17.1` | Aprovisionar y eliminar el laboratorio. |
| k3d | `5.9.0` con K3s `v1.35.5+k3s1` | Ejecutar los nodos de Kubernetes como contenedores. |
| kubectl | CI usa `v1.35.5` | Aplicar los manifiestos y verificar el clúster. |

Los comandos de reproducción local usan PowerShell en Windows. En Linux se invoca npm como `npm`. El workflow ejecuta las pruebas automatizadas de integración en Ubuntu 24.04 con Bash, curl, jq y Chrome. El laboratorio usa el motor Docker del equipo o del runner y se puede reproducir sin una cuenta de un proveedor cloud.

Ejecute los comandos desde la raíz del repositorio. En un equipo con acceso al proyecto, se puede obtener el código con Git.

```powershell
git clone https://github.com/AndresCoseani/weatherops-devops.git
Set-Location -LiteralPath '.\weatherops-devops'
```

## Ejecución de la API en el equipo

```powershell
npm.cmd ci
npm.cmd run typecheck
npm.cmd test
npm.cmd run build
npm.cmd start
```

El servidor usa el puerto `3000` por defecto. Se puede cambiar con la variable de entorno `PORT`. Desde otra terminal, compruebe la respuesta HTTP.

```powershell
Invoke-RestMethod 'http://127.0.0.1:3000/health'
Invoke-RestMethod 'http://127.0.0.1:3000/weather?city=Cordoba'
```

La consulta de Córdoba devuelve un pronóstico fijo.

```json
{
  "city": "Cordoba",
  "temperatureC": 24,
  "condition": "sunny",
  "source": "simulated"
}
```

### Rutas HTTP

| Solicitud | Resultado | Acceso en Kubernetes |
| --- | --- | --- |
| `GET /` | `200` con el nombre de la API y sus rutas públicas. | Ingress y Service. |
| `GET /health` | `200` con el estado del proceso. | Ingress y Service. |
| `GET /ready` | `200` si la aplicación puede recibir tráfico y `503` cuando no está lista. | Ingress y Service. |
| `GET /weather?city=Cordoba` | `200` con los datos simulados de la ciudad. | Ingress y Service. |
| `GET /weather` | `400` si falta el parámetro `city` o es inválido. | Ingress y Service. |
| `GET /weather?city=Unknown` | `404` si la ciudad no pertenece al catálogo. | Ingress y Service. |
| `GET /metrics` | `200` con métricas HTTP y del proceso en formato Prometheus. | Interno. Por Ingress devuelve `404`. |

Finalice `npm.cmd start` con `Ctrl+C` cuando termine la prueba local.

## Construcción y ejecución con Docker

La etapa de compilación instala las dependencias desde `package-lock.json` y genera `dist/`. La etapa final instala solo las dependencias de producción y copia el código compilado. El contenedor ejecuta Node.js como usuario `node`. `.dockerignore` limita el contexto a los archivos necesarios para construir la imagen.

Compruebe el motor Docker y construya la imagen. Para la prueba directa se publica el puerto del contenedor únicamente en loopback.

```powershell
docker info --format '{{.OSType}}'
docker build --tag weatherops:local .
docker run --detach --name weatherops-local --publish 127.0.0.1:8080:3000 weatherops:local

Invoke-RestMethod 'http://127.0.0.1:8080/health'
Invoke-RestMethod 'http://127.0.0.1:8080/weather?city=Cordoba'
docker exec weatherops-local id
```

`docker info` debe indicar `linux`. Las solicitudes deben devolver HTTP `200` y el usuario del contenedor debe ser `node` con UID `1000`. Para verificar el cierre ordenado, detenga el contenedor, compruebe sus logs y elimine el contenedor de prueba.

```powershell
docker stop --timeout 10 weatherops-local
docker logs weatherops-local
docker inspect --format '{{.State.ExitCode}}' weatherops-local
docker rm weatherops-local
```

El resultado esperado es el mensaje `WeatherOps is shutting down` y el código de salida `0`. La imagen `weatherops:local` queda disponible para importarla en el clúster.

## Aprovisionamiento con Terraform y despliegue en Kubernetes

Terraform gestiona una red Docker de tipo bridge mediante el proveedor Docker. El módulo k3d aprovisiona Kubernetes sobre esa red con un nodo servidor y, de forma predeterminada, un nodo worker. Los nodos del laboratorio son contenedores Docker.

| Variable | Valor predeterminado | Función |
| --- | --- | --- |
| `cluster_name` | `weatherops-lab` | Nombre del clúster y su red. |
| `worker_count` | `1` | Nodos worker adicionales al servidor. |
| `http_port` | `18080` | Puerto local para las peticiones que reciben Traefik y el Ingress. |
| `api_port` | `16550` | Puerto local de la API de Kubernetes. |

Los puertos del laboratorio se enlazan a `127.0.0.1`. El estado de Terraform se guarda localmente. El estado, los planes y el kubeconfig se excluyen del repositorio.

Para reproducir la configuración documentada basta con los valores predeterminados de `infra/local/variables.tf`. La prueba local construye `weatherops:local` desde el Dockerfile y la importa a k3d. Este recorrido funciona con el motor Docker local y sin credenciales de un proveedor cloud, un archivo `terraform.tfvars` ni acceso al paquete de GHCR.

### Crear el laboratorio

En Windows, los siguientes comandos usan el contexto `desktop-linux` de Docker Desktop y un kubeconfig dedicado. Antes de aplicar, revise que el plan muestre la red y el módulo del clúster.

```powershell
$env:DOCKER_HOST = docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}'
New-Item -ItemType Directory -Force -Path '.kube' | Out-Null
$env:KUBECONFIG = Join-Path (Get-Location).Path '.kube\weatherops-lab.yaml'

terraform fmt -check -recursive infra
terraform '-chdir=infra/local' init '-input=false' '-lockfile=readonly'
terraform '-chdir=infra/local' validate
terraform '-chdir=infra/local' plan '-out=weatherops.tfplan'
terraform '-chdir=infra/local' apply weatherops.tfplan

$config = k3d kubeconfig get weatherops-lab
if ($LASTEXITCODE -ne 0) { throw 'No se pudo obtener el kubeconfig del laboratorio.' }
$config | Set-Content -LiteralPath $env:KUBECONFIG -Encoding Ascii

kubectl --kubeconfig $env:KUBECONFIG config current-context
kubectl --kubeconfig $env:KUBECONFIG wait --for=condition=Ready nodes --all --timeout=180s
kubectl --kubeconfig $env:KUBECONFIG get nodes
```

El contexto esperado es `k3d-weatherops-lab` y, con los valores predeterminados, deben aparecer dos nodos `Ready`. La primera ejecución descarga las imágenes de Kubernetes y de sus componentes.

### Desplegar y verificar el Ingress

La aplicación se ejecuta en el namespace `weatherops`. El Deployment comprueba `/ready` para admitir tráfico y `/health` para verificar que el proceso sigue operativo. El Service interno escucha en el puerto `80` y dirige las solicitudes al puerto `3000` del contenedor.

```powershell
k3d image import weatherops:local --cluster weatherops-lab
kubectl --kubeconfig $env:KUBECONFIG apply -k k8s
kubectl --kubeconfig $env:KUBECONFIG -n weatherops rollout status deployment/weatherops --timeout=240s
kubectl --kubeconfig $env:KUBECONFIG -n weatherops get pods,service,ingress,hpa
```

Una vez que Traefik esté disponible, compruebe las rutas públicas y el acceso interno a métricas. Si el Ingress todavía no responde, revise `kubectl --kubeconfig $env:KUBECONFIG -n kube-system get deployments,pods` para comprobar el estado de Traefik.

```powershell
Invoke-RestMethod 'http://127.0.0.1:18080/health'
Invoke-RestMethod 'http://127.0.0.1:18080/weather?city=Cordoba'
curl.exe --silent --show-error --output NUL --write-out '%{http_code}\n' 'http://127.0.0.1:18080/metrics'

kubectl --kubeconfig $env:KUBECONFIG get --raw '/api/v1/namespaces/weatherops/services/http:weatherops:http/proxy/metrics' |
  Select-String '^http_requests_total'
```

Las dos primeras solicitudes deben devolver el estado correcto y el pronóstico simulado. La consulta a `/metrics` por Ingress debe devolver `404` y la consulta interna debe incluir el contador HTTP.

## Monitoreo con Prometheus y Grafana

Prometheus descubre los Pods listos de WeatherOps y toma una muestra cada 10 segundos. El dashboard de Grafana tiene cuatro paneles para solicitudes por segundo, latencia p95 de `/weather`, respuestas 5xx y Pods accesibles para Prometheus.

```powershell
kubectl --kubeconfig $env:KUBECONFIG apply -k monitoring
kubectl --kubeconfig $env:KUBECONFIG -n weatherops rollout status deployment/prometheus --timeout=240s
kubectl --kubeconfig $env:KUBECONFIG -n weatherops rollout status deployment/grafana --timeout=240s
```

En terminales separadas, habilite el acceso local a cada servicio con `port-forward`. Los archivos de kubeconfig de estos ejemplos se resuelven desde la raíz del repositorio.

```powershell
kubectl --kubeconfig .kube/weatherops-lab.yaml -n weatherops port-forward --address 127.0.0.1 service/prometheus 19090:9090
```

```powershell
kubectl --kubeconfig .kube/weatherops-lab.yaml -n weatherops port-forward --address 127.0.0.1 service/grafana 13000:3000
```

- **Prometheus.** Abra [Targets](http://127.0.0.1:19090/targets) y compruebe que al menos un target del job `weatherops` está `UP`.
- **Grafana.** Abra el [dashboard de WeatherOps](http://127.0.0.1:13000/d/weatherops/weatherops). El acceso en este laboratorio es de solo lectura. En otra terminal, haga varias consultas a `http://127.0.0.1:18080/weather?city=Cordoba` y espere al menos dos intervalos de recolección para ver el tráfico.

Ambos servicios son internos y se consultan por loopback mediante esos port-forwards. Los datos de monitoreo se guardan en volúmenes temporales del clúster.

## Escalado y gestión de recursos

El HPA usa CPU de Metrics Server y puede mantener entre **1 y 3 réplicas**. El Deployment solicita `50m` de CPU y `64Mi` de memoria por Pod, con límites de `250m` y `128Mi`. El objetivo del HPA es el **60 % del request de CPU**. Kubernetes usa una ventana de estabilización de 60 segundos para el descenso de réplicas.

El [script de carga](scripts/load.mjs) genera solicitudes normales a la API del laboratorio. El [script de verificación](scripts/test-hpa.sh) comprueba las réplicas disponibles antes, durante y después de la carga. Para consultar el estado local del escalador y el consumo actual:

```powershell
kubectl --kubeconfig $env:KUBECONFIG -n weatherops get hpa
kubectl --kubeconfig $env:KUBECONFIG -n weatherops top pods
```

En CI se observaron **1 → 3 → 1 réplicas disponibles**. La reducción de réplicas y la eliminación del clúster liberan capacidad del laboratorio. La evidencia registra uso de recursos y limpieza del entorno.

### Eliminar el laboratorio

Cierre los port-forwards con `Ctrl+C`. Desde la terminal usada para aprovisionar el clúster, revise y confirme el plan de destrucción.

```powershell
terraform '-chdir=infra/local' destroy
k3d cluster list
docker network ls --filter name=weatherops-lab
docker ps -a --filter name=k3d-weatherops-lab-
docker volume ls --filter name=k3d-weatherops-lab-images
```

La verificación final debe mostrar que se eliminaron el clúster, su red, sus contenedores y el volumen de importación de imágenes.

## Pipeline de GitHub Actions

| Job | Cuándo se ejecuta | Resultado |
| --- | --- | --- |
| `check` | Pull requests y pushes a `main`. | Instala dependencias desde el lockfile, verifica tipos, ejecuta tests, compila y analiza el código con Semgrep. En pull requests también comprueba el build Docker. |
| `publish` | Push a `main` después de `check`. | Construye y publica en GHCR una imagen etiquetada con el SHA del commit. Entrega su digest al job siguiente. |
| `integration` | Después de `publish`. | Descarga la imagen por digest, crea el laboratorio con Terraform, ejecuta el rollout y verifica el Ingress, ZAP pasivo, el HPA y el monitoreo. Comprueba la limpieza y adjunta las evidencias. |

GitHub Container Registry (GHCR) almacena las imágenes Docker. La etiqueta `sha-<commit>` asocia la imagen con el código fuente. El digest `sha256:…` identifica el artefacto publicado y permite descargar exactamente la imagen construida en ese run. El runner carga esa imagen en k3d con la etiqueta local `weatherops:local`.

GitHub Actions genera el token temporal `GITHUB_TOKEN` para cada job. `publish` tiene permiso de escritura en paquetes e `integration` usa permiso de lectura para descargar la imagen. El workflow obtiene este token automáticamente, sin configurar secretos en el repositorio. La limpieza está configurada para ejecutarse aunque fallen comprobaciones previas, y los artifacts permiten revisar los resultados después de que el laboratorio se haya eliminado.

### Controles de seguridad

- **SAST.** Semgrep analiza el código de la API con una regla versionada para detectar el uso de `eval` y `new Function`. Un hallazgo de esa regla bloquea el job de validación.
- **Análisis dinámico pasivo.** ZAP observa cuatro solicitudes GET a la API desplegada en el laboratorio. Se verifican los códigos HTTP esperados, se genera un informe JSON y se bloquea el job cuando el informe contiene una alerta de riesgo alto.
- **Ejecución.** La API corre como usuario no root, usa el sistema de archivos raíz en modo de solo lectura en Kubernetes y prescinde de un token de ServiceAccount en su Pod. El endpoint de métricas queda fuera del Ingress.

## Evidencias de la ejecución completa

El commit `36bc690` completó los tres jobs del pipeline. Se pueden abrir los logs y descargar los informes desde la página del run con acceso al repositorio. [Ejecución de CI/CD 49953673013](https://github.com/AndresCoseani/weatherops-devops/actions/runs/49953673013)

| Comprobación | Resultado observado |
| --- | --- |
| Aplicación y build | 15 tests aprobados, compilación correcta y publicación de la imagen. |
| Registry y despliegue | La imagen publicada se descargó por digest. Terraform creó el laboratorio y Kubernetes completó el rollout. |
| Ingress | `/health` y `/weather` respondieron con los datos esperados. `/metrics` dio `404` por Ingress y devolvió métricas por el Service interno. |
| SAST y análisis dinámico pasivo | Semgrep reportó cero hallazgos para la regla configurada y ZAP reportó cero alertas sobre las cuatro solicitudes analizadas. |
| Prometheus y Grafana | Targets `UP`, consulta positiva de tráfico y captura del dashboard con cuatro paneles. |
| HPA y limpieza | Escalado de una a tres réplicas y regreso a una. Eliminación verificada de la red, los contenedores y el volumen temporal del laboratorio. |

| Artifact | Archivos de referencia |
| --- | --- |
| `semgrep-report` | `semgrep.json`. |
| `integration-evidence` | Referencia de la imagen, pruebas HTTP, recursos de Kubernetes, informe de ZAP, registro de escalado, métricas de Prometheus, captura de Grafana y registro de limpieza. |

GitHub Actions conserva estos artifacts durante 14 días desde su creación.
