# PlantAI

**Aplicación móvil con inteligencia artificial para detectar el tizón temprano y el tizón tardío (rancha) en hojas de papa y recomendar un tratamiento autorizado, incluso sin conexión a internet.**

PlantAI se desarrolló como parte de una tesis de Ingeniería de Sistemas e Informática, pensada para los productores de papa del distrito de San Pablo de Pillao (Huánuco, Perú). El agricultor toma una fotografía de la hoja, la aplicación identifica si la planta está sana o tiene alguna de las dos enfermedades y le muestra qué producto aplicar, en qué dosis y con qué periodo de carencia, usando solo productos con registro vigente en el SENASA.

---

## Contenido

1. [¿Qué hace la aplicación?](#qué-hace-la-aplicación)
2. [Cómo funciona por dentro](#cómo-funciona-por-dentro)
3. [Modelos de inteligencia artificial](#modelos-de-inteligencia-artificial)
4. [Tecnologías utilizadas](#tecnologías-utilizadas)
5. [Estructura del proyecto](#estructura-del-proyecto)
6. [Requisitos](#requisitos)
7. [Instalación y ejecución](#instalación-y-ejecución)
8. [Pruebas](#pruebas)
9. [Reentrenar los modelos](#reentrenar-los-modelos)
10. [Seguridad y claves](#seguridad-y-claves)
11. [Limitaciones conocidas](#limitaciones-conocidas)
12. [Créditos de los datos](#créditos-de-los-datos)
13. [Licencia y autoría](#licencia-y-autoría)

---

## ¿Qué hace la aplicación?

| Función | Descripción | ¿Funciona sin internet? |
|---|---|---|
| **Diagnóstico por foto** | Clasifica la hoja en *planta sana*, *tizón temprano* o *tizón tardío* y muestra el porcentaje de certeza. | Sí |
| **Filtro de fotos ("portero")** | Antes del diagnóstico, comprueba que la foto muestre una planta vista de cerca. Si es una pared, un objeto, un texto o un paisaje, avisa «No vemos una planta de papa». | Sí |
| **Recomendación de tratamiento** | Muestra productos autorizados por el SENASA para la enfermedad detectada, con su dosis, su periodo de carencia y medidas preventivas. Como máximo muestra diez productos, filtrados por etapa del cultivo, severidad y rotación de grupos FRAC. | Sí (tras la primera sincronización) |
| **Aviso de resultado dudoso** | Si la certeza es menor de 70 %, o si una parte de la foto muestra otra enfermedad con 85 % o más, la app no muestra el tratamiento directamente y pide otra foto más cercana. | Sí |
| **Historial** | Guarda cada análisis con fecha, foto, resultado y certeza. Los registros hechos sin señal se suben solos al recuperar la conexión. | Sí (se sincroniza después) |
| **Asistente de consultas** | Responde preguntas escritas o por voz en español sencillo, limitado al catálogo de productos registrados (no inventa productos ni dosis). | No, requiere internet |
| **Alertas climáticas** | Avisa cuando la humedad, la lluvia o el frío favorecen las enfermedades o hay riesgo de helada. Las notificaciones quedan programadas en el teléfono. | Parcialmente: necesita internet para descargar el pronóstico |
| **Cuidado del suelo** | Apartado informativo con orientaciones basadas en guías técnicas. | Sí |
| **Modo claro y oscuro** | Se elige desde el perfil. | Sí |

---

## Cómo funciona por dentro

```
 Foto del agricultor (cámara o galería)
            │
            ▼
 ┌──────────────────────────┐
 │ 1. Portero (portero.tflite)│  ¿Es un cultivo visto de cerca?
 └──────────────────────────┘  Si la probabilidad de "cultivo" < 0.35 → aviso
            │ sí
            ▼
 ┌──────────────────────────┐
 │ 2. Clasificador          │  papa_sana / tizon_temprano / tizon_tardio
 │    (plantai.tflite)      │  Si la certeza < 0.70 → resultado dudoso
 └──────────────────────────┘
            │
            ▼
 ┌──────────────────────────┐
 │ 3. Catálogo local        │  Productos SENASA, dosis, carencia y
 │    (copia de Supabase)   │  medidas preventivas para la clase detectada
 └──────────────────────────┘
            │
            ▼
   Resultado + recomendación  ──►  Historial (Cloud Firestore)
```

**Pasos clave del procesamiento de la imagen** (`lib/services/classifier_service.dart`):

- La foto se limita a 1,600 píxeles en su lado mayor para procesarla más rápido.
- Para el clasificador, la foto completa se reduce a **224 × 224 píxeles** con un filtro que **promedia los píxeles** (el mismo que usó Roboflow al preparar los datos) y los valores se normalizan entre 0 y 1. Si se usa otro método de reducción, el modelo pierde exactitud sin mostrar ningún error.
- Para el portero se usa el **cuadrado central** de la foto, tal como se evaluó en el entrenamiento.
- Ambos modelos reciben un tensor `[1, 3, 224, 224]` (formato NCHW). La app detecta el formato automáticamente.
- Al iniciar, la app comprueba que el número de salidas de cada modelo coincida con su archivo de etiquetas; si no coinciden, muestra un error en lugar de dar diagnósticos equivocados.

---

## Modelos de inteligencia artificial

Los dos modelos usan la arquitectura **YOLO11n-cls** (Ultralytics), entrenada con transferencia de aprendizaje desde ImageNet y exportada a **LiteRT (TensorFlow Lite)**. Cada uno pesa alrededor de **6 MB** y se ejecuta dentro del teléfono.

| Archivo en `assets/model/` | Qué hace | Clases (orden) |
|---|---|---|
| `plantai.tflite` + `labels.txt` | Clasificador de enfermedades | `papa_sana`, `tizon_tardio`, `tizon_temprano` |
| `portero.tflite` + `portero_labels.txt` | Filtro de fotos que no son cultivo | `cultivo`, `no_cultivo` |

> **Importante:** si reemplazas un modelo, reemplaza **siempre** también su archivo de etiquetas y vuelve a compilar la app (`flutter run`). Con *hot reload* no se cargan los modelos nuevos.

### Desempeño del clasificador (versión actual)

| Evaluación | Resultado |
|---|---|
| Fotos completas del subconjunto de prueba | **98.5 %** de exactitud (256 de 260), F1 macro 0.97 |
| Fotos de campo del subconjunto de prueba | 91.1 % (41 de 45) |
| Recortes de plantas sanas con suelo visible | 94.2 % (65 de 69) |
| Fotos nuevas de campo, ajenas al conjunto de datos | 60.0 % (9 de 15); no reconoció ninguno de los 5 casos de rancha |

La versión actual se entrenó con **recortes guiados por los contornos de las lesiones**. Esto corrigió un sesgo de la primera versión, que confundía las plantas sanas rodeadas de tierra con tizón tardío. Sin embargo, la confusión entre la rancha y el tizón temprano en fotos nuevas de campo **sigue siendo la principal limitación** (ver [Limitaciones conocidas](#limitaciones-conocidas)).

### Desempeño del portero

| Evaluación | Resultado |
|---|---|
| Validación (2,704 imágenes) | **99.4 %** de exactitud |
| Cultivo aceptado con umbral 0.35 | 99.5 % (incluye el 100 % de las fotos de campo propias) |
| No cultivo rechazado con umbral 0.35 | 99.4 % (paredes, objetos, interiores, paisajes, textos y pinturas) |
| Prueba con 31 fotos tomadas con el celular | 31 de 31 correctas |

---

## Tecnologías utilizadas

| Área | Herramienta |
|---|---|
| Aplicación móvil | Flutter y Dart |
| Inferencia en el teléfono | LiteRT / TensorFlow Lite (`tflite_flutter`) |
| Entrenamiento de modelos | Ultralytics YOLO11n-cls, PyTorch, Kaggle Notebooks (GPU T4) |
| Preparación de datos | Roboflow |
| Autenticación | Firebase Authentication (correo verificado y Google) |
| Historial de diagnósticos | Cloud Firestore (con persistencia local) |
| Catálogo de tratamientos y fotos | Supabase (PostgreSQL y Storage) |
| Asistente y medidas preventivas | API de Gemini (Google) |
| Clima | Google Weather API |
| Voz | `speech_to_text` y `flutter_tts` |
| Notificaciones | `flutter_local_notifications` |

---

## Estructura del proyecto

```
plantai/
├── assets/
│   ├── model/            # Modelos .tflite y sus etiquetas
│   ├── images/           # Logos e imágenes de la interfaz
│   ├── animations/       # Animaciones Lottie
│   └── fonts/            # Fuente Inter
├── lib/
│   ├── main.dart         # Punto de entrada
│   ├── design_system.dart# Colores, tipografía y estilos
│   ├── models/           # Clases de datos (diagnóstico, usuario, clima…)
│   ├── screens/          # Pantallas de la app
│   ├── services/         # Lógica: clasificador, recomendación, Firebase,
│   │                     # Supabase, IA, clima, notificaciones…
│   └── widgets/          # Componentes reutilizables
├── test/                 # Pruebas unitarias y de widgets
├── entrenamiento/        # Notebooks y scripts para entrenar los modelos
├── android/  ios/        # Proyectos nativos
├── .env.example          # Plantilla de variables de entorno
└── pubspec.yaml          # Dependencias
```

Archivos más importantes:

| Archivo | Para qué sirve |
|---|---|
| `lib/services/classifier_service.dart` | Carga los modelos, prepara la foto, ejecuta el portero y el clasificador y aplica los umbrales. |
| `lib/services/recomendacion_service.dart` | Descarga la recomendación (vista `v_recomendacion`) y las medidas preventivas de Supabase y guarda una copia en el teléfono para usarla sin conexión. |
| `lib/services/filtro_recomendacion.dart` | Elige como máximo diez productos según la etapa del cultivo, la severidad y la rotación de grupos FRAC. |
| `lib/services/catalog_service.dart` | Consulta el catálogo de productos (`product_catalog`) en Supabase. |
| `lib/services/scan_service.dart` | Guarda y lee el historial en Cloud Firestore. |
| `lib/services/ia_service.dart` | Conexión con la API de Gemini. |
| `lib/services/asistente_service.dart` | Adapta las medidas preventivas al clima, la etapa y el daño informado. |
| `lib/services/weather_service.dart` y `alerta_clima.dart` | Pronóstico del clima y alertas. |

---

## Requisitos

- **Flutter** (canal estable) con **Dart 3.12** o superior.
- **Android Studio** (o VS Code) con el SDK de Android. La app requiere **Android 7.0 (API 24)** o superior.
- Una cuenta de **Firebase**, un proyecto de **Supabase** y claves de **Google AI Studio (Gemini)** y **Google Weather API**.

Comprueba tu instalación con:

```bash
flutter doctor
```

---

## Instalación y ejecución

### 1. Clonar el repositorio

```bash
git clone https://github.com/MILAGROS-47/PlantAI.git
cd PlantAI
flutter pub get
```

### 2. Crear el archivo `.env`

Copia la plantilla y completa tus propias claves:

```bash
cp .env.example .env
```

| Variable | Dónde se obtiene | Para qué se usa |
|---|---|---|
| `GEMINI_API_KEY` | [Google AI Studio](https://aistudio.google.com/) | Asistente de consultas y medidas preventivas |
| `GEMINI_MODEL` | Opcional | Nombre del modelo de Gemini; si se deja vacío, la app elige uno disponible |
| `GOOGLE_WEATHER_API_KEY` | Google Cloud Console (Weather API) | Pronóstico y alertas climáticas |
| `SUPABASE_URL` | Supabase → Project Settings → API | Conexión al catálogo y al almacenamiento de fotos |
| `SUPABASE_ANON_KEY` | Supabase → Project Settings → API | Clave pública del proyecto |

> El archivo `.env` es obligatorio para compilar, porque `pubspec.yaml` lo incluye como recurso. **Nunca lo subas a GitHub** (ya está en `.gitignore`).

### 3. Configurar Firebase

1. Crea un proyecto en la [consola de Firebase](https://console.firebase.google.com/).
2. Agrega una app Android con el paquete **`com.plantai.app`**.
3. Descarga `google-services.json` y colócalo en `android/app/`.
4. En **Authentication**, activa los proveedores **Correo electrónico/contraseña** y **Google**. Para el inicio de sesión con Google, registra la huella **SHA-1** de tu equipo:
   ```bash
   cd android && ./gradlew signingReport
   ```
5. Crea una base de datos **Cloud Firestore**. El historial se guarda en `users/{uid}/scans/{scanId}`. Configura reglas para que cada usuario solo lea y escriba sus propios datos, por ejemplo:
   ```
   rules_version = '2';
   service cloud.firestore {
     match /databases/{database}/documents {
       match /users/{uid}/{document=**} {
         allow read, write: if request.auth != null && request.auth.uid == uid;
       }
     }
   }
   ```

### 4. Configurar Supabase

La app lee el catálogo de tratamientos desde Supabase. El proyecto debe tener:

| Recurso | Tipo | Contenido |
|---|---|---|
| `v_recomendacion` | Vista | Une enfermedades, productos y tratamientos (dosis, carencia, grupo FRAC…) |
| `product_catalog` | Tabla | Productos registrados en el SENASA |
| `medidas_preventivas` | Tabla | Prácticas culturales por enfermedad |
| `detections` | Bucket de Storage (público) | Fotografías de los análisis |

> Activa la **seguridad por filas (RLS)** en las tablas y en el bucket, permitiendo solo la lectura pública del catálogo. La clave `anon` es pública por diseño y solo es segura con RLS activo.

### 5. Ejecutar

Conecta un celular Android (con depuración USB) o abre un emulador y ejecuta:

```bash
flutter run
```

Al iniciar un análisis, la consola debe mostrar:

```
MODELO: 3 clases -> [papa_sana, tizon_tardio, tizon_temprano]
PORTERO: cargado -> [cultivo, no_cultivo] (umbral 0.35)
```

Para generar el instalador:

```bash
flutter build apk --release
```

---

## Pruebas

```bash
flutter test
```

Incluye pruebas del buscador de productos, del filtro de recomendaciones y de la simplificación de textos.

---

## Reentrenar los modelos

Los notebooks de la carpeta `entrenamiento/` se ejecutan en **Kaggle** con GPU:

| Notebook | Genera |
|---|---|
| `PlantAI_enfermedades_v3.ipynb` | `plantai.tflite` y `labels.txt` (versión actual del clasificador) |
| `PlantAI_portero.ipynb` | `portero.tflite` |
| `PlantAI_enfermedades_v2.ipynb`, `PlantAI_no_papa_*.ipynb` | Versiones anteriores, conservadas como referencia |

Pasos generales:

1. Sube el notebook a Kaggle y activa **GPU** e **Internet** en *Settings*.
2. Guarda tu clave de Roboflow en **Add-ons → Secrets** con el nombre `ROBOFLOW_API_KEY`. **No la escribas en ninguna celda.**
3. Agrega los datasets que indica el notebook con **+ Add Input**.
4. Ejecuta todas las celdas y descarga el `.tflite` desde el panel **Output** antes de cerrar la sesión.
5. Copia el modelo y sus etiquetas en `assets/model/` y vuelve a compilar la app.

---

## Seguridad y claves

- `.env`, `google-services.json`, `GoogleService-Info.plist`, `key.properties` y los archivos de firma (`.jks`, `.keystore`) están excluidos en `.gitignore`. Cada persona debe usar sus propias claves.
- El `.env` se empaqueta dentro del APK. Si distribuyes el instalador, **restringe tus claves** en Google Cloud Console (por nombre de paquete y huella SHA-1) y fija límites de uso.
- Las recomendaciones de la app tienen carácter **referencial**: no reemplazan la evaluación de un profesional en sanidad vegetal.

---

## Limitaciones conocidas

- La mayoría de las imágenes de entrenamiento provienen de PlantVillage, con fondos uniformes; el desempeño baja con fotografías tomadas en la parcela.
- En la evaluación de campo con estudiantes de Ingeniería Agronómica (realizada con la primera versión del modelo), el acierto fue de **70 %**, y los errores fueron casos de rancha clasificados como tizón temprano con certezas altas.
- La versión actual todavía no reconoce bien la rancha en fotografías nuevas de campo. Se necesitan más fotos de rancha tomadas de cerca en la parcela.
- Solo reconoce tres clases. No detecta otras enfermedades de la papa (roña, marchitez bacteriana…) ni deficiencias nutricionales.
- El asistente y la adaptación de las medidas preventivas requieren conexión a internet.

---

## Créditos de los datos

- **Fotografías de campo** tomadas en San Pablo de Pillao (Huánuco, Perú) y revisadas por un especialista en fitopatología. No se incluyen en este repositorio.
- **PlantVillage Dataset**, para las imágenes complementarias del clasificador y la clase "cultivo" del portero.
- Para la clase "no cultivo" del portero: **Natural Images**, **Intel Image Classification**, **Caltech-101**, **Describable Textures Dataset (DTD)**, **MIT Indoor Scenes** y **Best Artworks of All Time**, disponibles en Kaggle.
- **Registro oficial de plaguicidas del SENASA (SIGIA)** y guías técnicas del **INIA** y del **CIP** para el catálogo de tratamientos.

Cada conjunto de datos conserva su propia licencia; revísala antes de reutilizarlo.

---

## Licencia y autoría

Desarrollado por **Milagros Vara Teodoro** como parte de la tesis para optar el título profesional de Ingeniera de Sistemas e Informática en la **Universidad de Ciencias y Humanidades** (Lima, Perú), 2026.

El código de este repositorio se distribuye bajo la **licencia MIT**: puedes usarlo, modificarlo y distribuirlo libremente, siempre que conserves el aviso de autoría. Consulta el archivo [`LICENSE`](LICENSE) para ver el texto completo.

Si utilizas este trabajo, por favor cita la tesis correspondiente.
