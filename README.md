# Armador LEGO 3D

Entorno 3D en Flutter para armar y desarmar construcciones con ladrillos LEGO.
Cada pieza se toma con el mouse, se mueve, se rota y encaja en los studs de otra.
No hay un boton de "armar": el ensamblaje es manual, pieza por pieza.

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

## Arquitectura

Capas con dependencias en un solo sentido. El dominio no conoce Flutter ni el motor 3D.

```
lib/
  domain/        Dart puro: grid LEGO, catalogo, construccion, encaje, historial
  application/   Casos de uso (AssemblyController). Unica puerta para cambiar el modelo
  interaction/   Mouse y teclado -> camara y casos de uso. Camara orbital suavizada
  rendering/     Adaptador a three_js. Unica capa que conoce el motor
  ui/            Paneles flotantes en Flutter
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

| LDraw | Pieza |
|-------|-------|
| 3003 | Ladrillo 2x2 |
| 3001 | Ladrillo 2x4 |
| 3004 | Ladrillo 1x2 |
| 3005 | Ladrillo 1x1 |
| 3022 | Plate 2x2 |
| 3020 | Plate 2x4 |
| 3811 | Placa base 32x32 |

Para agregar una pieza: convertirla con `tools/ldraw2glb`, copiar el GLB a
`assets/parts/` y declararla en `BrickCatalog`.

Los colores son los oficiales de `LDConfig.ldr`.

## Ejecutar

Requiere Flutter 3.44 o superior (probado con 3.50.1).

```bash
flutter pub get
flutter run -d chrome
flutter test
```

Compilar para publicar:

```bash
flutter build web --release
```

## Pruebas

`test/domain/` cubre el encaje, las colisiones, las pilas, la rotacion y el historial.

## Hoja de ruta

- Mas piezas LDraw (tejas, placas con agujero, ruedas) y conectores no stud.
- Version Windows y Android (mismo codigo; requiere toolchains nativos).
- Gestos tactiles: pellizcar para zoom, dos dedos para girar.
- Guardar y abrir construcciones en formato `.ldr`.
- Instancias por GPU para construcciones de miles de piezas.

LEGO es una marca de The LEGO Group, que no patrocina ni respalda este proyecto.
LDraw es una marca de Estate of James Jessiman.
