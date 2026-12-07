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
- Barra superior (escritorio y movil): Archivo (Nueva, Importar, Exportar, Importar LDraw, tamano de base), Ejemplos (avion, casa, auto, ciudad, dragon, fenix, serpiente marina y auto blanco) y deshacer, rehacer, sonido y ayuda. En ancho compacto, Piezas y la ayuda se abren desde la misma barra.
- Nueva vacia la placa sin confirmar. Importar y Ejemplos reemplazan la escena y encuadran la camara. Las tres se deshacen.
- Base: 32x32 o 48x48 studs. Al agrandar se conservan las piezas; al achicar se quitan las que quedan fuera y el historial se descarta. Un modelo guardado recuerda su base.
- Colgar: apuntar a la mitad baja de la cara lateral de una pieza elevada ofrece colocar la pieza debajo, encajada en su base. Levantar la pieza de arriba se lleva lo que cuelga solo de ella.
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

92 tipos de pieza en diez categorias, mas las placas base 3811 (32x32) y 3867 (16x16, nueve forman la base de 48x48):

| Categoria | Piezas LDraw |
|-----------|--------------|
| Ladrillos | 3003, 3001, 3002, 2456, 3007, 3005, 3004, 3622, 3010, 3009, 3008 |
| Plates | 3024, 3023, 3623, 3710, 3666, 3022, 3021, 3020, 3795, 3034, 3031, 3958, 3460, 3832, 3032, 3035, 3030, 3036, 41539 |
| Tiles | 3070b, 3069b, 3068b, 63864, 2431, 6636, 26603, 87079 |
| Pendientes | 3039, 3040b, 3298, 3665, 3038, 3037, 4286, 60481, 3660 |
| Redondas | 3062b, 4073, 3941, 4032, 4589, 3942 |
| Especiales | 3245a, 2453, 2454, 3700, 3701, 3894, 60592, 60593, 60594, 60596 |
| Naturaleza | 3742, 35473, 2423, 2417, 3470, 3471, 3778, 33320, 2546, 30115, 11602, 12888, 35757, 30103, 12891 |
| Ciudad | 44336, 44342, 611, 612, 98138, 25269, 54200, 15573 |
| Vehiculos | chasis-4600, 3787, 3788, 3823, 3829c01 |
| Laterales | 87087, 4070, 30414, 11211 |

**Calles.** Las cuatro placas de calle (recta, curva, cruce y T) miden 32x32 y un plate de alto. Los studs estan solo en las aceras; el asfalto es liso. Una calle encaja en la base y recibe piezas en sus aceras. El cuerpo de 4 LDU de la pieza LDraw se estira a un plate entero al convertirla.

**Chasis con ruedas.** `chasis-4600` es la placa 4600 con dos ruedas (4624 y 3641), convertida como una sola pieza desde `tools/ldraw2glb/composite/`. Su huella es 2x2 y las ruedas sobresalen a los lados. Rueda: se apoya sobre la base o sobre cualquier cara plana, no solo sobre studs. Las ruedas toman el color de la pieza.

**Laterales.** 87087, 30414 y 11211 declaran sus studs de cara (`SideStud`). Colocar piezas sobre ellos pide piezas giradas sobre un lado, que la cuadricula (medios studs en horizontal, plates en vertical) no representa todavia.

**Granja.** El caballo es la 4493c01 de LDraw: una malla, huella de 2x6 studs (sus cuatro patas), cabeza y cola sobresalen como las copas de los arboles. Heno, valla y bebedero (`heno-2x4`, `valla-1x4`, `bebedero-2x4`) son piezas compuestas con cajas y studs de LDraw en `tools/ldraw2glb/composite/`. Elegir el heno cambia el color de la paleta a Tostado.

**Puertas.** Marco y hoja son piezas separadas, como en LEGO. `hoja-60623` (LDraw 60623) entra en el marco 60596 y `hoja-3644` (LDraw 3644) en el 30179: `fillsOpeningOf` declara el marco, y la hoja solo cabe en su huella exacta, a la altura del piso del marco. Con otro marco, o corrida medio stud, choca como cualquier pieza. Los marcos 3579, 60599, 3417, 33227 y 28327 no tienen hoja.

**Vidrios.** Cinco vidrios llenan el hueco de las ventanas 60592, 60593, 60594, 2493b y 30185 con el mismo mecanismo que las hojas (`fillsOpeningOf`): misma huella y altura que la ventana, nacen en Cristal (47) y se recolorean con el grupo Transparentes. La malla flota sobre el piso de la ventana: `0 BASE_Y <y>` en `composite/<id>.ldr` fija ese plano. El vidrio de la ventana saliente va corrido un stud en z para centrarlo en el marco.

**Minifigura.** Una sola pieza en Naturaleza, junto a los animales (`minifigura`, compuesta en `tools/ldraw2glb/composite/minifigura.ldr`): cadera 3815b, piernas 3816c y 3817c, torso con brazos y manos 76382 y cabeza 3626b. Huella 2x1 (sus pies). No se arma por partes y recolorear tine toda la figura de un color.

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
Una pieza compuesta va en `tools/ldraw2glb/composite/<id>.ldr`; la linea `0 BASE_Y <y>` fija su plano inferior en LDU.
La malla ligera (`assets/parts_lo/`) sale de la misma conversion con `LOWPOLY=1`, y la miniatura con `node thumbs.mjs`.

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

## Importar LDraw

Archivo > Importar LDraw lee `.ldr` y `.mpd` (`domain/ldraw_import.dart`).

- Los submodelos se aplanan multiplicando matrices; el color 16 se hereda del padre.
- Ejes y unidades: -Y es arriba, 20 LDU = 1 stud, 8 LDU = 1 plate. El mundo de la app es el LDraw girado 180 grados sobre x, igual que las mallas convertidas.
- Una pieza del catalogo que solo gira sobre el eje vertical y cae en medios studs y plates enteros es una pieza normal. Si esta inclinada, boca abajo, espejada o fuera de la cuadricula queda como pieza fija: se dibuja tal cual, no se mueve ni encaja.
- Una pieza que no esta en el catalogo se dibuja como caja gris; el aviso da cuantas son. El tamano sale de `ldraw_part_sizes.dart`; si falta, 1x1 de un ladrillo.
- El modelo se centra en la placa y su fondo se apoya en y = 0. Si pasa de 32 studs usa la base de 48.
- Los colores fuera de la paleta pasan al mas cercano.
- El origen LDraw de cada pieza (centro de huella y plano inferior) esta medido en `ldraw_origins.dart` con `tools/ldraw2glb`: `ORIGINS_ONLY=1 ORIGINS=origins.json node convert.mjs <ldraw> ./out <ids>` y `node gen-dart-tables.mjs`.

Las piezas fijas viajan en el JSON (`fixed`). Las piezas con giros que no son de 90 grados, o con medidas que no son studs enteros (rotulas, bisagras), se importan como piezas fijas en su posicion exacta.

## Ejemplos

`assets/models/` trae avion, casa, auto y ciudad; `assets/examples/` trae cuatro modelos del OMR (dragon, fenix, serpiente marina y auto blanco), que se importan con el lector LDraw: 713, 469, 469 y 24 piezas, sin cajas grises. Auto y ciudad salen de `tool/gen_examples.dart`:

```bash
flutter test tool/gen_examples.dart
```

Cada pieza se valida con el encaje antes de escribir el JSON. La ciudad (base 48x48, 485 piezas) trae seis casas con ventanas, puerta y techo a dos aguas, dos autos, faroles y arboles sobre una calle recta.

## Rendimiento

Cada pieza es una malla propia. La ciudad suma unas 485 mallas, el doble de llamadas de dibujo con sombras. Las piezas en reposo no se actualizan por cuadro. Si un celular lo siente, la mejora es agrupar las piezas fijas por color (instancias por GPU).

## Hoja de ruta

- Piezas giradas sobre un lado para usar los studs laterales (SNOT): la cuadricula necesita una altura comun entre plates y medios studs.
- Mas piezas LDraw y conectores no stud (ejes, bisagras).
- Ruedas con su propio color.
- Version Windows y Android (mismo codigo; requiere toolchains nativos).
- Instancias por GPU para construcciones de miles de piezas.

## Licencias de terceros

- Mallas de piezas: biblioteca [LDraw](https://library.ldraw.org), licencia CC BY 4.0 (las piezas de la version usada).
  Atribucion: piezas de la LDraw Parts Library, convertidas a GLB con `tools/ldraw2glb`.
  - Caballo: pieza 4493c01, autor Willy Tschager [Holly-Wood]. [library.ldraw.org/library/official/parts/4493c01.dat](https://library.ldraw.org/library/official/parts/4493c01.dat)
  - Hojas de puerta: 60623, autor Alex Taylor [anathema]; 3644, autor James Jessiman.
  - Vidrios: 60601, autor Michael Heidemann [mikeheide]; 60602, autor Alex Taylor [anathema]; 86210, autor Magnus Forsberg [MagFors]; 2494, autor James Jessiman; 30186, autor Luis E. Fernandez [lfernand] (CC BY 2.0 y CC BY 4.0).
  - Minifigura: cadera 3815b, autor Nils Schmidt [BlackBrick89]; piernas 3816c y 3817c, autor Max Martin Richter [MMR1988]; torso con brazos 76382, autor Magnus Forsberg [MagFors]; cabeza 3626b, autor Tore Eriksson [Tore_Eriksson].
  - Heno, valla y bebedero: cajas propias con los studs `stud.dat` y la caja `box.dat` de las primitivas LDraw.
- Modelos de ejemplo: [Official Model Repository](https://library.ldraw.org/omr) de LDraw, licencia CC BY 4.0. Los archivos `.mpd` de `assets/examples/` conservan su encabezado original.
  - Dragon, Fenix y Serpiente marina: set 31161 Medieval Dragon (Creator 3-in-1), autor Philippe Hurbain [Philo]. [library.ldraw.org/omr/sets/5814](https://library.ldraw.org/omr/sets/5814)
  - Auto blanco: set 6426 Super Cycle Center, autor Ken Drew [Ken]. [library.ldraw.org/omr/sets/5840](https://library.ldraw.org/omr/sets/5840)
- Sonidos: grabaciones de Freesound con licencia CC0 1.0 y sonidos de Kenney (CC0).
  Fuentes y autores en `assets/sounds/CREDITS.md`.

LEGO es una marca de The LEGO Group, que no patrocina ni respalda este proyecto.
LDraw es una marca de Estate of James Jessiman.
