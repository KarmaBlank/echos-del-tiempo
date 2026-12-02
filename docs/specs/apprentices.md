# Spec: aprendices de los vecinos (DISEÑO para mostrar, sin programar)

Pedido del dueño (P18 "B", P19 "A", P20 "por ahí va", 02/12/2026). Nada de
esto está aprobado para programar: se muestra primero.

## 1. Qué hace hoy cada vecino

| Vecino | Oficio | Bioma | Beneficio en el pueblo | Además |
|---|---|---|---|---|
| Ilda | Herbolaria | Bosque | Pociones curan +v % | Semillas de helecho y arándano |
| Velda | Archivista | Ruinas | Se ven v salas más al entrar a una mazmorra | Semillas de lirio y calabaza |
| Kael | Instructor | Cavernas | +v % de XP en misiones para el grupo | Requisitos del Coliseo |
| Brann | Forjador | Grieta | Mejoras de forja v % más baratas | Vende menas y lingotes; encargos de forja |
| Oren | Vidente | Abismo | Vida llena al volver y +v % de vida máxima | Semillas de trigo y rosa |

## 2. Cómo llega un aprendiz

1. Cuando el vecino alcanza su nivel de amistad más alto (o su casa está
   al máximo), un día avisa que trae a alguien para que aprenda el oficio.
2. Al día siguiente aparece el aprendiz con su propia cama en la casa del
   vecino. No ocupa otra casa.
3. **Mientras están los dos**, el pueblo tiene el beneficio de siempre más
   la ayuda nueva del aprendiz (§ 3).
4. Más adelante el vecino avisa que vuelve a su bioma a investigar algo
   de su oficio. Queda como **evento en ese bioma**: se lo puede ir a
   buscar y acompañar.
5. Si no se lo acompaña, puede morir afuera. El **aprendiz se queda** y
   mantiene el servicio. El pueblo nunca pierde la función.

## 3. La ayuda de cada aprendiz (algo nuevo, nunca solo un número)

| Aprendiz de | Ayuda nueva |
|---|---|
| **Brann** | Vende minerales raros. De vez en cuando, una mejora de fusión gratis. A su nivel máximo, **una vez por arma legendaria**, el jugador elige una de dos: cambiar el elemento o la pasiva especial, **o** una ranura de fusión por encima del límite. |
| **Ilda** | Cada día deja una **poción especial** en un cofre. Vende **semillas raras**. |
| **Velda** | **Marca la sala secreta** de las mazmorras. Cada día cuenta un **rumor**. |
| **Kael** | Pone un **muñeco de práctica** en el pueblo. Una vez por semana, **reparto de pasivas gratis**. |
| **Oren** | **Predice el élite o evento de mañana**. A veces se equivoca (los ecos pueden engañar). |

## 4. Preguntas abiertas para el dueño

1. ¿Los aprendices tienen nombre propio fijo, o un nombre de una lista?
   (Propuesta: nombre fijo cada uno, que lo escriba el dueño en el
   editor de NPC.)
2. ¿Qué dispara la llegada: la amistad máxima, la casa al máximo o un
   evento de historia?
3. ¿Cuánto tiempo pasa entre que llega el aprendiz y el vecino se va a
   investigar? (Propuesta: una estación, unos 7 días jugados.)
4. Si se acompaña al vecino y vuelve con vida, ¿se quedan los dos para
   siempre? (Propuesta: sí, con las dos ayudas.)
5. ¿Con qué frecuencia sale la fusión gratis de Brann y cuántas veces se
   equivoca Oren? (Propuesta: fusión gratis 1 vez por semana; Oren
   acierta el 75 %.)
