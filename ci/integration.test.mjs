// Run by ci/integration.sh, against the gateway of a temporary stack.
import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';

const GATEWAY = 'http://gateway:8080';

async function call(path, body) {
  const res = await fetch(GATEWAY + path, {
    method: body ? 'POST' : 'GET',
    headers: { 'Content-Type': 'application/json' },
    body: body && JSON.stringify(body),
    signal: AbortSignal.timeout(10_000),
  });
  const text = await res.text();
  try {
    return { status: res.status, body: JSON.parse(text) };
  } catch {
    return { status: res.status, body: text };
  }
}

async function createProduct(stock) {
  const { status, body } = await call('/api/catalog/products', {
    name: 'Integration test',
    price: 10,
    stock,
  });
  assert.equal(status, 201);
  return body.id;
}

const stockOf = async (id) =>
  (await call(`/api/catalog/products/${id}`)).body.stock;

const order = (productId, quantity) =>
  call('/api/orders', { productId, quantity, customerEmail: 'it@test.com' });

async function notificationsSent() {
  const { body } = await call('/metrics/notification');
  return Number(/^shop_notifications_total (\d+)/m.exec(body)[1]);
}

describe('Integration', () => {
  test('every service is healthy and runs the expected version', async () => {
    assert.deepEqual(await call('/health'), { status: 200, body: 'OK' });
    assert.equal((await call('/version')).body.version, process.env.VERSION);
  });

  test('an order lowers the stock and sends one notification', async () => {
    const id = await createProduct(10);
    const before = await notificationsSent();

    assert.equal((await order(id, 3)).status, 201);
    assert.equal(await stockOf(id), 7);

    // The notification goes through Kafka, so it arrives a little later.
    for (let i = 0; i < 40 && (await notificationsSent()) === before; i++) {
      await sleep(500);
    }
    assert.equal(await notificationsSent(), before + 1);
  });

  test('an order larger than the stock is refused and changes nothing', async () => {
    const id = await createProduct(2);

    assert.equal((await order(id, 3)).status, 409);
    assert.equal(await stockOf(id), 2);
  });

  test('simultaneous orders never sell more than the stock', async () => {
    const id = await createProduct(2);

    const results = await Promise.all(
      Array.from({ length: 10 }, () => order(id, 1)),
    );

    const count = (status) => results.filter((r) => r.status === status).length;
    assert.deepEqual(
      { sold: count(201), refused: count(409) },
      { sold: 2, refused: 8 },
    );
    assert.equal(await stockOf(id), 0);
  });

  test('GraphQL returns the products and the orders together', async () => {
    const id = await createProduct(5);
    await order(id, 1);

    const { body } = await call('/graphql', {
      query: '{ products { id stock } orders { productId quantity } }',
    });
    assert.equal(body.errors, undefined);
    assert.equal(body.data.products.find((p) => Number(p.id) === id).stock, 4);
    assert.equal(
      body.data.orders.filter((o) => Number(o.productId) === id).length,
      1,
    );
  });
});
