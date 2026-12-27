import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { of } from 'rxjs';
import request from 'supertest';
import { App } from 'supertest/types';
import { setupApp } from '../src/app.setup';
import { Order } from '../src/orders/order.entity';
import { OrdersController } from '../src/orders/orders.controller';
import { OrdersService } from '../src/orders/orders.service';

// Real HTTP server, validation and order rules. Only PostgreSQL, stock-service
// (gRPC) and Kafka are replaced with fakes.
describe('Orders API', () => {
  const validOrder = {
    productId: 1,
    quantity: 2,
    customerEmail: 'client@test.com',
  };

  let app: INestApplication<App>;
  let orders: Order[];
  const checkAndReserve = jest.fn();
  const emit = jest.fn();

  const repository = {
    create: (dto: Partial<Order>) => dto,
    save: (dto: Partial<Order>) => {
      const order = {
        ...dto,
        id: orders.length + 1,
        status: 'confirmed',
        createdAt: new Date('2026-01-01T00:00:00Z'),
      } as Order;
      orders.push(order);
      return Promise.resolve(order);
    },
    find: () => Promise.resolve(orders),
    findOneBy: ({ id }: { id: number }) =>
      Promise.resolve(orders.find((order) => order.id === id) ?? null),
  };

  beforeAll(async () => {
    const module = await Test.createTestingModule({
      controllers: [OrdersController],
      providers: [
        OrdersService,
        { provide: getRepositoryToken(Order), useValue: repository },
        {
          provide: 'STOCK_SERVICE',
          useValue: { getService: () => ({ checkAndReserve }) },
        },
        { provide: 'KAFKA_CLIENT', useValue: { emit } },
      ],
    }).compile();

    app = module.createNestApplication();
    setupApp(app);
    await app.init();
  });

  beforeEach(() => {
    orders = [];
    jest.resetAllMocks();
    checkAndReserve.mockReturnValue(of({ available: true, message: '' }));
  });

  afterAll(() => app.close());

  it('POST /orders creates an order: 201', async () => {
    const response = await request(app.getHttpServer())
      .post('/orders')
      .send(validOrder)
      .expect(201);

    expect(response.body).toEqual({
      id: 1,
      ...validOrder,
      status: 'confirmed',
      createdAt: '2026-01-01T00:00:00.000Z',
    });
    expect(emit).toHaveBeenCalledWith('order.created', expect.anything());
  });

  it.each([
    ['a quantity of zero', { ...validOrder, quantity: 0 }],
    ['a quantity sent as text', { ...validOrder, quantity: '2' }],
    ['an invalid email', { ...validOrder, customerEmail: 'not-an-email' }],
    ['an empty body', {}],
  ])('POST /orders refuses %s: 400', async (_case, body) => {
    await request(app.getHttpServer()).post('/orders').send(body).expect(400);

    expect(checkAndReserve).not.toHaveBeenCalled();
    expect(orders).toHaveLength(0);
  });

  it('POST /orders refuses an order larger than the stock: 409', async () => {
    checkAndReserve.mockReturnValue(
      of({ available: false, message: 'Insufficient stock for product 1' }),
    );

    const response = await request(app.getHttpServer())
      .post('/orders')
      .send(validOrder)
      .expect(409);

    expect(response.body).toMatchObject({
      message: 'Insufficient stock for product 1',
    });
    expect(orders).toHaveLength(0);
    expect(emit).not.toHaveBeenCalled();
  });

  it('GET /orders/:id returns an order that was created: 200', async () => {
    const server = app.getHttpServer();
    await request(server).post('/orders').send(validOrder).expect(201);

    const response = await request(server).get('/orders/1').expect(200);

    expect(response.body).toMatchObject({ id: 1, ...validOrder });
  });

  it('GET /orders/:id reports an unknown order: 404', async () => {
    const response = await request(app.getHttpServer())
      .get('/orders/999')
      .expect(404);

    expect(response.body).toMatchObject({ message: 'Order 999 not found' });
  });

  it('GET /orders/:id refuses an id that is not a number: 400', () =>
    request(app.getHttpServer()).get('/orders/abc').expect(400));
});
