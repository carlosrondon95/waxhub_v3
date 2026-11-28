// Tests de firestore.rules. Ejecutar con: npm run test:emulator
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const rulesPath = fileURLToPath(new URL('../firestore.rules', import.meta.url));

let env;

const ana = () => env.authenticatedContext('ana').firestore();
const luis = () => env.authenticatedContext('luis').firestore();
const anon = () => env.unauthenticatedContext().firestore();

/** Escribe datos saltándose las reglas (preparación de cada test). */
async function seed(fn) {
  await env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
}

function disco(userId, extra = {}) {
  return {
    userId,
    artista: 'Kraftwerk',
    titulo: 'Computer World',
    genero: 'Electronic',
    anio: '1981',
    sello: 'EMI',
    portadaUrl: '',
    favorito: false,
    ...extra,
  };
}

/** Alta de perfil + reserva de nombre en una sola operación atómica. */
function registrar(db, uid, nombre) {
  const key = nombre.trim().toLowerCase();
  const batch = writeBatch(db);
  batch.set(doc(db, 'usuarios', uid), {
    nombre,
    nombreKey: key,
    createdAt: serverTimestamp(),
  });
  batch.set(doc(db, 'usernames', key), { uid, createdAt: serverTimestamp() });
  return batch.commit();
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-waxhub',
    firestore: { rules: readFileSync(rulesPath, 'utf8') },
  });
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

describe('acceso anónimo', () => {
  it('no puede listar usuarios ni discos', async () => {
    await assertFails(getDocs(collection(anon(), 'usuarios')));
    await assertFails(getDocs(collection(anon(), 'discos')));
  });

  it('no puede leer un perfil ni un disco concretos', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'usuarios', 'ana'), { nombre: 'Ana' });
      await setDoc(doc(db, 'discos', 'd1'), disco('ana'));
    });
    await assertFails(getDoc(doc(anon(), 'usuarios', 'ana')));
    await assertFails(getDoc(doc(anon(), 'discos', 'd1')));
  });

  it('no puede escribir nada', async () => {
    await assertFails(setDoc(doc(anon(), 'discos', 'd1'), disco('ana')));
    await assertFails(setDoc(doc(anon(), 'usuarios', 'ana'), { nombre: 'Ana' }));
  });

  it('puede comprobar si un nombre está libre, pero no listarlos', async () => {
    await seed((db) => setDoc(doc(db, 'usernames', 'ana'), { uid: 'ana' }));
    await assertSucceeds(getDoc(doc(anon(), 'usernames', 'ana')));
    await assertSucceeds(getDoc(doc(anon(), 'usernames', 'libre')));
    await assertFails(getDocs(collection(anon(), 'usernames')));
  });
});

describe('perfil y nombres de usuario', () => {
  it('permite registrarse reservando el nombre en el mismo lote', async () => {
    await assertSucceeds(registrar(ana(), 'ana', 'Ana'));
  });

  it('rechaza un perfil con nombre reservado si falta la reserva', async () => {
    await assertFails(
      setDoc(doc(ana(), 'usuarios', 'ana'), { nombre: 'Ana', nombreKey: 'ana' }),
    );
  });

  it('rechaza reservar un nombre que ya es de otro usuario', async () => {
    await registrar(ana(), 'ana', 'Ana');
    await assertFails(registrar(luis(), 'luis', 'Ana'));
  });

  it('rechaza reservar un nombre sin que el perfil lo use', async () => {
    await registrar(ana(), 'ana', 'Ana');
    await assertFails(
      setDoc(doc(ana(), 'usernames', 'acaparado'), { uid: 'ana' }),
    );
  });

  it('rechaza crear el perfil de otra persona', async () => {
    await assertFails(setDoc(doc(ana(), 'usuarios', 'luis'), { nombre: 'X' }));
  });

  it('rechaza campos desconocidos en el perfil', async () => {
    await assertFails(
      setDoc(doc(ana(), 'usuarios', 'ana'), { nombre: 'Ana', admin: true }),
    );
  });

  it('solo el dueño lee su perfil', async () => {
    await registrar(ana(), 'ana', 'Ana');
    await assertSucceeds(getDoc(doc(ana(), 'usuarios', 'ana')));
    await assertFails(getDoc(doc(luis(), 'usuarios', 'ana')));
  });

  it('permite cambiar el nombre moviendo la reserva y contando el cambio', async () => {
    await registrar(ana(), 'ana', 'Ana');
    const db = ana();
    const batch = writeBatch(db);
    batch.update(doc(db, 'usuarios', 'ana'), {
      nombre: 'Anita',
      nombreKey: 'anita',
      nombreCambioCount: 1,
    });
    batch.set(doc(db, 'usernames', 'anita'), { uid: 'ana' });
    batch.delete(doc(db, 'usernames', 'ana'));
    await assertSucceeds(batch.commit());
  });

  it('rechaza cambiar el nombre sin avanzar el contador', async () => {
    await registrar(ana(), 'ana', 'Ana');
    const db = ana();
    const batch = writeBatch(db);
    batch.update(doc(db, 'usuarios', 'ana'), { nombre: 'Anita', nombreKey: 'anita' });
    batch.set(doc(db, 'usernames', 'anita'), { uid: 'ana' });
    await assertFails(batch.commit());
  });

  it('rechaza un tercer cambio de nombre', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'usuarios', 'ana'), {
        nombre: 'Ana',
        nombreKey: 'ana',
        nombreCambioCount: 2,
      });
      await setDoc(doc(db, 'usernames', 'ana'), { uid: 'ana' });
    });
    const db = ana();
    const batch = writeBatch(db);
    batch.update(doc(db, 'usuarios', 'ana'), {
      nombre: 'Otra',
      nombreKey: 'otra',
      nombreCambioCount: 3,
    });
    batch.set(doc(db, 'usernames', 'otra'), { uid: 'ana' });
    await assertFails(batch.commit());
  });

  it('rechaza rebajar el contador de cambios', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'usuarios', 'ana'), { nombre: 'Ana', nombreCambioCount: 2 });
    });
    await assertFails(
      updateDoc(doc(ana(), 'usuarios', 'ana'), { nombreCambioCount: 0 }),
    );
  });

  it('permite a un usuario antiguo reclamar su nombre sin gastar un cambio', async () => {
    await seed((db) =>
      setDoc(doc(db, 'usuarios', 'ana'), { nombre: 'Ana', email: 'ana@example.com' }),
    );
    const db = ana();
    const batch = writeBatch(db);
    batch.update(doc(db, 'usuarios', 'ana'), { nombreKey: 'ana' });
    batch.set(doc(db, 'usernames', 'ana'), { uid: 'ana' });
    await assertSucceeds(batch.commit());
  });

  it('permite actualizar el avatar sin tocar el nombre', async () => {
    await registrar(ana(), 'ana', 'Ana');
    await assertSucceeds(
      updateDoc(doc(ana(), 'usuarios', 'ana'), { avatarUrl: 'https://bff/a.jpg' }),
    );
  });

  it('no deja borrar la reserva mientras el perfil la usa', async () => {
    await registrar(ana(), 'ana', 'Ana');
    await assertFails(deleteDoc(doc(ana(), 'usernames', 'ana')));
  });

  it('no deja borrar la reserva de otro usuario', async () => {
    await registrar(ana(), 'ana', 'Ana');
    await assertFails(deleteDoc(doc(luis(), 'usernames', 'ana')));
  });

  it('permite borrar la cuenta: perfil y reserva en el mismo lote', async () => {
    await registrar(ana(), 'ana', 'Ana');
    const db = ana();
    const batch = writeBatch(db);
    batch.delete(doc(db, 'usuarios', 'ana'));
    batch.delete(doc(db, 'usernames', 'ana'));
    await assertSucceeds(batch.commit());
  });
});

describe('discos', () => {
  it('el dueño crea, lee, edita y borra sus discos', async () => {
    const db = ana();
    await assertSucceeds(setDoc(doc(db, 'discos', 'd1'), disco('ana')));
    await assertSucceeds(getDoc(doc(db, 'discos', 'd1')));
    await assertSucceeds(updateDoc(doc(db, 'discos', 'd1'), { favorito: true }));
    await assertSucceeds(deleteDoc(doc(db, 'discos', 'd1')));
  });

  it('acepta la ficha ampliada (tracklist, estilos, listas, estado)', async () => {
    await assertSucceeds(
      setDoc(
        doc(ana(), 'discos', 'd1'),
        disco('ana', {
          referencia: '123',
          estado: 'deseado',
          estilos: ['Synth-pop'],
          formato: 'Vinyl, LP',
          pais: 'Germany',
          tracklist: [{ position: 'A1', title: 'Computer World', duration: '5:05' }],
          listIds: ['l1'],
          addedAt: serverTimestamp(),
          favoritedAt: null,
        }),
      ),
    );
  });

  it('acepta editar un documento antiguo con el campo timestamp', async () => {
    await seed((db) =>
      setDoc(doc(db, 'discos', 'd1'), disco('ana', { timestamp: new Date() })),
    );
    await assertSucceeds(updateDoc(doc(ana(), 'discos', 'd1'), { favorito: true }));
  });

  it('nadie más puede leer, editar ni borrar un disco ajeno', async () => {
    await seed((db) => setDoc(doc(db, 'discos', 'd1'), disco('ana')));
    const db = luis();
    await assertFails(getDoc(doc(db, 'discos', 'd1')));
    await assertFails(updateDoc(doc(db, 'discos', 'd1'), { favorito: true }));
    await assertFails(deleteDoc(doc(db, 'discos', 'd1')));
  });

  it('la consulta de la colección solo funciona filtrada por el propio usuario', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'discos', 'd1'), disco('ana'));
      await setDoc(doc(db, 'discos', 'd2'), disco('luis'));
    });
    const db = ana();
    await assertSucceeds(
      getDocs(query(collection(db, 'discos'), where('userId', '==', 'ana'))),
    );
    await assertFails(
      getDocs(query(collection(db, 'discos'), where('userId', '==', 'luis'))),
    );
    await assertFails(getDocs(collection(db, 'discos')));
  });

  it('rechaza crear un disco a nombre de otro usuario', async () => {
    await assertFails(setDoc(doc(ana(), 'discos', 'd1'), disco('luis')));
  });

  it('rechaza cambiar el dueño de un disco', async () => {
    await seed((db) => setDoc(doc(db, 'discos', 'd1'), disco('ana')));
    await assertFails(updateDoc(doc(ana(), 'discos', 'd1'), { userId: 'luis' }));
  });

  it('rechaza datos inválidos', async () => {
    const db = ana();
    await assertFails(setDoc(doc(db, 'discos', 'a'), disco('ana', { titulo: '' })));
    await assertFails(
      setDoc(doc(db, 'discos', 'b'), disco('ana', { titulo: 'x'.repeat(201) })),
    );
    await assertFails(setDoc(doc(db, 'discos', 'c'), disco('ana', { favorito: 'sí' })));
    await assertFails(setDoc(doc(db, 'discos', 'd'), disco('ana', { estado: 'otro' })));
    await assertFails(setDoc(doc(db, 'discos', 'e'), disco('ana', { hack: 1 })));
    await assertFails(
      setDoc(doc(db, 'discos', 'f'), disco('ana', { descripcion: 'x'.repeat(2001) })),
    );
  });
});

describe('listas personalizadas', () => {
  it('el dueño gestiona sus listas', async () => {
    const db = ana();
    const ref = doc(db, 'usuarios', 'ana', 'listas', 'l1');
    await assertSucceeds(setDoc(ref, { nombre: 'Techno', createdAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(ref, { nombre: 'Ambient' }));
    await assertSucceeds(getDocs(collection(db, 'usuarios', 'ana', 'listas')));
    await assertSucceeds(deleteDoc(ref));
  });

  it('nadie más accede a las listas de otro usuario', async () => {
    await seed((db) =>
      setDoc(doc(db, 'usuarios', 'ana', 'listas', 'l1'), { nombre: 'Techno' }),
    );
    const db = luis();
    await assertFails(getDoc(doc(db, 'usuarios', 'ana', 'listas', 'l1')));
    await assertFails(
      setDoc(doc(db, 'usuarios', 'ana', 'listas', 'l2'), { nombre: 'Intruso' }),
    );
  });

  it('rechaza nombres vacíos o demasiado largos', async () => {
    const db = ana();
    await assertFails(
      setDoc(doc(db, 'usuarios', 'ana', 'listas', 'l1'), { nombre: '' }),
    );
    await assertFails(
      setDoc(doc(db, 'usuarios', 'ana', 'listas', 'l2'), { nombre: 'x'.repeat(41) }),
    );
  });
});
