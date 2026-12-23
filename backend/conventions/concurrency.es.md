# Concurrencia

Cómo evitar condiciones de carrera cuando dos requests escriben al mismo tiempo. Las transacciones
están en [architecture.md §13](architecture.es.md#13-consistencia-y-transacciones).

## 1. Cuándo hay carrera

Hay carrera cuando un caso de uso **verifica y luego escribe**: lee, decide en código y escribe sin
que la escritura repita la condición. Entre la lectura y la escritura, otro request cambia el dato.

```ts
// Mal: dos requests simultáneos publican dos veces y emiten dos eventos
const post = await repo.findById(id, organizationId);
if (post.status !== 'draft') throw new PostAlreadyPublishedError(id);
await db.query('update posts set status = $2 where id = $1', [id, 'published']);
```

La verificación en código sirve para dar un error claro. La garantía la da la base.

## 2. Técnica por caso

| Caso | Técnica | Señal de conflicto |
| --- | --- | --- |
| Transición de estado | `update … where id and organization_id and status = '<origen>' returning …` | 0 filas |
| Edición concurrente de un recurso con `version` | `set version = version + 1 … where version = $n returning …` | 0 filas |
| Unicidad | Restricción `unique` en la migración; el repo traduce la violación a un error `conflict` | Violación `23505` |
| Invariante entre filas (máximo N fotos, saldo) | `select … for update` de la fila padre dentro de la transacción | — |
| Contadores | `set total = total + $n`, atómico en la base | — |
| Tarea única entre instancias | `pg_try_advisory_lock`; no se implementa hasta que exista el caso | Lock no obtenido |

```sql
-- Transición de estado
update posts set status = 'published'
 where id = $1 and organization_id = $2 and status = 'draft'
returning id, status;

-- Edición concurrente
update projects set name = $3, version = version + 1
 where id = $1 and organization_id = $2 and version = $4
returning id, name, version;
```

- La condición va en el `where` de la misma sentencia que escribe, nunca en un `select` anterior.
- El caso de uso mapea la fila que devuelve `returning`, no la copia que leyó antes.
- `unique`, `check` y FK se declaran en la migración; el código no los replica con consultas.

## 3. `version`

- Llevan `version` solo los recursos que más de un usuario puede editar a la vez. Se listan en la
  sección "Concurrencia" del `AGENTS.md` del módulo.
- Columna `version integer not null default 1`; cada escritura hace `version = version + 1`.
- El DTO de salida incluye `version` y el DTO de escritura la exige. Si falta, 422.
- Las transiciones de estado no usan `version`: la condición es el estado de origen.

## 4. Resolver 0 filas

0 filas no dice la causa. El caso de uso relee con el filtro de organización:

| Relectura | Respuesta |
| --- | --- |
| No existe | Error `not_found` del módulo (404) |
| Existe | Error `conflict` del módulo (409) con `current`: el DTO de salida de la fila releída |

El borde incluye `current` en `error.current` (ver `http-contract.md` §5). El conflicto no se reintenta
en el servidor: decide el cliente.

## 5. Idempotencia

`Idempotency-Key` es obligatorio solo en:

- Operaciones con efecto externo: pagos, emails, llamadas a terceros que cobran o notifican.
- Endpoints que un cliente reintenta solo: tools MCP de escritura, cola offline de móvil.

| Situación | Respuesta |
| --- | --- |
| Key nueva | Ejecuta y guarda la respuesta |
| Key repetida, mismo body | Devuelve la respuesta guardada sin ejecutar |
| Key repetida, otro body | 422 `IDEMPOTENCY_KEY_REUSED` |
| Key repetida, primera ejecución en curso | 409 `IDEMPOTENCY_KEY_IN_PROGRESS` |

- Tabla técnica `idempotency_keys` en `platform/database`: `key`, `actor`, hash del body, respuesta y
  expiración (24 h). La key se registra en la misma transacción que la escritura.
- Los listeners son idempotentes por `eventId` (ver [architecture.md §12](architecture.es.md#12-eventos-y-listeners)).

## 6. Prohibido

- `select` para comprobar unicidad antes de un `insert`.
- Leer, modificar en código y escribir el valor completo (read-modify-write) sin `version` ni lock.
- Mutex o locks en memoria para proteger datos de la base: no sirven con más de una instancia.
- Reintentar automáticamente una escritura que devolvió conflicto.
- `select … for update` fuera de una transacción o sobre tablas de otro módulo.

## 7. Tests

- Cada escritura condicional tiene un test de integración: con estado de origen o `version` viejos
  devuelve conflicto y no cambia la fila.
- Cada restricción `unique` tiene un test que verifica la traducción a `conflict`.
- Cada transición que publica un evento tiene un test con dos llamadas en paralelo: exactamente una
  tiene éxito y se publica un solo evento.

```ts
it('publica una sola vez con dos requests simultáneos', async () => {
  const post = await givenDraftWithPhoto();
  const results = await Promise.allSettled([publishPost(post.id, author), publishPost(post.id, author)]);
  expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
  expect(bus.published(PostPublishedEvent)).toHaveLength(1);
});
```

## 8. Checklist

- [ ] Ninguna escritura depende de un `select` previo sin condición en el `where`.
- [ ] Los recursos con `version` están listados en el `AGENTS.md` del módulo.
- [ ] 0 filas se resuelve con relectura: 404 o 409 con `current`.
- [ ] Violaciones de `unique` traducidas a un error `conflict` del módulo.
- [ ] `Idempotency-Key` en operaciones con efecto externo o clientes que reintentan.
- [ ] Tests de conflicto y, si hay evento, de llamadas en paralelo.
