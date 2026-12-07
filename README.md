# Armador LEGO 3D

Entorno 3D en Flutter para armar y desarmar construcciones con ladrillos LEGO.
Cada pieza se toma con el mouse, se mueve, se rota y encaja en los studs de otra.
No hay un boton de "armar": el ensamblaje es manual, pieza por pieza.

Demo: https://tonymmmc.github.io/ArmadorLego/ (funciona en escritorio y celular).

## Controles

| Entrada | Accion |
|---------|--------|
| Arrastrar una pieza del panel | Crear la pieza y ubicarla |
| Arrastrar una pieza de la escena | Moverla, junto con lo que tiene encajado encima |
| Arrastrar en vacio | Girar la camara |
| Clic derecho + arrastrar | Desplazar la camara |
| Rueda | Zoom hacia el cursor |
| `R` / `Shift+R` | Rotar 90 grados (al arrastrar o sobre la pieza bajo el cursor) |
| `Supr` | Quitar la pieza bajo el cursor |
| Soltar sobre el panel | Quitar la pieza arrastrada |
| Doble clic | Centrar la camara en la pieza |
| `Ctrl+Z` / `Ctrl+Y` | Deshacer / rehacer |
| `Esc` | Cancelar el arrastre |

- Colocar varias: clic (sin arrastrar) en una pieza del panel. La guia sigue al cursor y cada clic coloca una copia. Esc, clic derecho u otro clic en la misma pieza terminan.
- Copiar pieza y color: clic con la rueda sobre una pieza de la escena.
- Barra superior (escritorio y movil): Archivo (Nueva, Importar, Exportar), Ejemplos (avion, casa) y deshacer, rehacer, sonido y ayuda. En ancho compacto, Piezas y la ayuda se abren desde la misma barra.
- Nueva vacia la placa sin confirmar. Importar y Ejemplos reemplazan la escena y encuadran la camara. Las tres se deshacen.
- Piezas: panel plegable con el total y la cantidad por pieza y color, de mayor a menor. El total solo aparece ahi.

### Controles tactiles

Celulares y tablets. Mismas acciones que el mouse, sin teclado.

| Gesto | Accion |
|-------|--------|
| Arrastrar una pieza del panel hacia la escena | Crear la pieza y ubicarla |
| Tocar una pieza del panel | Colocar varias: cada toque en la escena coloca una copia; `Listo` termina |
| Arrastrar una pieza de la escena | Moverla con lo encajado encima; queda 84 px sobre el dedo |
| Tocar una pieza de la escena | Seleccionarla |
| Tocar el vacio | Quitar la seleccion |
| Arrastrar con un dedo en el vacio | Girar la camara |
| Dos dedos: pellizcar | Zoom |
| Dos dedos: arrastrar | Desplazar la camara |
| Doble toque en una pieza | Centrar la camara en ella |
| Boton rotar | Rotar 90 grados la pieza seleccionada o en el aire |
| Boton quitar | Quitar la pieza seleccionada o en el aire, con lo de encima |
| Botones deshacer y rehacer | Siempre visibles, sobre la barra inferior |

Con ancho menor a 900 px, o en Android e iOS, el catalogo pasa a una barra inferior
plegable: categorias, piezas y colores en listas horizontales. Plegada muestra la pieza
elegida, que tambien se arrastra. Mientras un dedo sostiene una pieza, la barra se pliega.
En la barra, arrastrar hacia arriba saca la pieza y arrastrar de lado desplaza la lista.

## Arquitectura

Capas con dependencias en un solo sentido. El dominio no conoce Flutter ni el motor 3D.

```
lib/
  domain/        Dart puro: grid LEGO, catalogo, construccion, encaje, historial
  application/   Casos de uso (AssemblyController). Unica puerta para cambiar el modelo
  interaction/   Mouse, teclado y tactil -> camara y casos de uso. Camara orbital suavizada
  rendering/     Adaptador a three_js. Unica capa que conoce el motor
  audio/         Sonidos de las acciones, a partir de eventos del controlador
  ui/            Paneles flotantes con shadcn_ui (blanco y negro)
```

```
ui -> interaction -> application -> domain
         |                ^
         v                |
     rendering -----------+
```

Decisiones:

- **Grid LEGO en unidades LDraw.** 1 stud = 20 LDU = 1 unidad de mundo. La altura se
  cuenta en plates (8 LDU). Un ladrillo mide 3 plates. Todo encaje es aritmetica entera.
- **Encaje por studs.** `PlacementSolver` sube el grupo hasta no chocar y lo deja caer
  hasta encajar en un stud o en la placa base. Una pieza sin conexion no es valida.
- **Levantar arrastra lo de encima.** Como en un ladrillo real, mover una pieza mueve la
  pila encajada sobre ella (`Assembly.stackFrom`).
- **Deshacer por ediciones.** Cada cambio es un `BuildEdit` (piezas quitadas y agregadas).
  Su inverso es el deshacer. Mover, rotar, crear y quitar usan el mismo tipo.
- **Fluidez.** La camara y las piezas siguen a su objetivo con suavizado exponencial
  `1 - e^(-k*dt)`, independiente de los FPS. El zoom mantiene fijo el punto bajo el cursor.
- **Motor intercambiable.** Solo `rendering/` importa `three_js`. El picking devuelve
  coordenadas de mundo; la logica de encaje corre en el dominio.

## Piezas

Las mallas salen de la biblioteca oficial [LDraw](https://library.ldraw.org), la misma
base de piezas que usan los editores LEGO de escritorio. `tools/ldraw2glb` las convierte
a GLB: +Y arriba, 1 unidad = 1 stud, origen en el centro de la base, un solo material
blanco que la app tine por color.

78 tipos de pieza en siete categorias, mas la placa base 3811 (32x32):

| Categoria | Piezas LDraw |
|-----------|--------------|
| Ladrillos | 3003, 3001, 3002, 2456, 3007, 3005, 3004, 3622, 3010, 3009, 3008 |
| Plates | 3024, 3023, 3623, 3710, 3666, 3022, 3021, 3020, 3795, 3034, 3031, 3958, 3460, 3832, 3032, 3035, 3030, 3036, 41539 |
| Tiles | 3070b, 3069b, 3068b, 63864, 2431, 6636, 26603, 87079 |
| Pendientes | 3039, 3040b, 3298, 3665, 3038, 3037, 4286, 60481, 3660 |
| Redondas | 3062b, 4073, 3941, 4032, 4589, 3942 |
| Especiales | 3245a, 2453, 2454, 3700, 3701, 3894, 60592, 60593, 60594, 60596 |
| Naturaleza | 3742, 35473, 2423, 2417, 3470, 3471, 3778, 33320, 2546, 30115, 11602, 12888, 35757, 30103, 12891 |

**Studs por celda.** Cada pieza declara en que celdas tiene studs arriba. Un tile no
tiene ninguno: no acepta piezas encima. Una pendiente solo los tiene en su fila alta.
`tools/ldraw2glb/analyze.mjs` mide esas celdas sobre la malla LDraw, no se escriben a mano.

Para agregar una pieza:

```bash
cd tools/ldraw2glb && npm install
node convert.mjs <ruta-ldraw> ./out <id>
node analyze.mjs        # medidas, altura y celdas con stud
```

Copiar el GLB a `assets/parts/` y declararla en `BrickCatalog` con los datos medidos.

Los colores son los oficiales de `LDConfig.ldr`.

## Sonido

Cada accion tiene su sonido: colocar (tres variantes al azar), levantar, rotar, quitar,
no encaja y deshacer. `SoundEffects` escucha los eventos del controlador; el dominio no
sabe que existe el audio. Se puede silenciar desde la barra.

Sonidos de encaje, levantar, rotar y quitar: grabaciones reales de ladrillos LEGO de
[Freesound](https://freesound.org), licencia CC0. Error y deshacer: [Kenney](https://kenney.nl),
CC0. Fuentes y cortes en `assets/sounds/CREDITS.md`.

## Guardar y ejemplos

La ultima construccion se guarda sola en el navegador (`localStorage`, 0,8 s despues
del ultimo cambio) y se restaura al abrir. Un contenido danado se ignora.
Formato JSON versionado, una pieza por linea, definido en `domain/build_codec.dart`:

```json
{"version":1,"bricks":[
{"part":"3003","color":4,"x":0,"y":0,"z":0,"turns":0}
]}
```

`part` es el numero LDraw, `color` su codigo, `x` y `z` van en medios studs, `y` en
plates y `turns` en cuartos de vuelta. Al leer se valida contra el catalogo y contra el
encaje (placa, choques, conexion). Los ejemplos de `assets/models/` usan el mismo formato.

## Ejecutar

Requiere Flutter 3.44 o superior (probado con 3.50.1). Los modelos 3D y los sonidos
vienen en el repositorio: no hay pasos previos.

```bash
flutter pub get
flutter run -d chrome
flutter test
```

Compilar para publicar:

```bash
flutter build web --release
```

La demo se publica sola en GitHub Pages con cada cambio en `main`
(`.github/workflows/pages.yml`, con `--base-href /ArmadorLego/`).

## Pruebas

`test/interaction/` cubre la lógica pura de gestos (toque o arrastre, sacar pieza del panel, pellizco). `test/ui/` cubre la barra inferior a 390 y 820 px.
`test/domain/` cubre el encaje, las colisiones, las pilas, la rotacion, el historial,
las celdas con stud (tiles y pendientes) y los studs fuera de celda (cono 2x2, hojas).

## Grid de medios studs

El grid horizontal cuenta medios studs. Un stud normal cae en el centro de su celda
(coordenada impar). El stud central de un cono 2x2 cae entre cuatro celdas (par). Una
base 2x2 recibe ese stud con su tubo central; una pieza 1x1 se corre medio stud para
quedar centrada. Las piezas redondas 1x1 tienen abajo un anillo del diametro del tubo
de un 2x2: calzan entre cuatro studs, de una pieza, de varias o de la placa base. Las
cuadradas 1x1 no. Plantas y animales usan su base real (1x1 o 2x2) y sobresalen.

## Hoja de ruta

- Mas piezas LDraw (ventanas, puertas, ruedas) y conectores no stud (ejes, bisagras).
- Version Windows y Android (mismo codigo; requiere toolchains nativos).
- Guardar y abrir construcciones en formato `.ldr`.
- Instancias por GPU para construcciones de miles de piezas.

## Licencias de terceros

- Mallas de piezas: biblioteca [LDraw](https://library.ldraw.org), licencia CC BY 2.0.
  Atribucion: piezas de la LDraw Parts Library, convertidas a GLB con `tools/ldraw2glb`.
- Sonidos: grabaciones de Freesound con licencia CC0 1.0 y sonidos de Kenney (CC0).
  Fuentes y autores en `assets/sounds/CREDITS.md`.

LEGO es una marca de The LEGO Group, que no patrocina ni respalda este proyecto.
LDraw es una marca de Estate of James Jessiman.
