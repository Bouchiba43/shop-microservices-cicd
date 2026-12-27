import { HttpService } from '@nestjs/axios';
import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { of, throwError } from 'rxjs';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from '../src/app.module';

// The real application and GraphQL schema. Only the HTTP calls to
// catalog-service and order-service are replaced with a fake.
describe('GraphQL API', () => {
  let app: INestApplication<App>;
  const get = jest.fn();

  const graphql = (query: string) =>
    request(app.getHttpServer()).post('/graphql').send({ query });

  beforeAll(async () => {
    const module = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(HttpService)
      .useValue({ get })
      .compile();

    app = module.createNestApplication();
    await app.init();
  });

  beforeEach(() => get.mockReset());
  afterAll(() => app.close());

  it('returns products and orders in one query, with only the requested fields', async () => {
    get.mockImplementation((url: string) =>
      url.endsWith('/products')
        ? of({ data: [{ id: 1, name: 'Laptop', price: 1200, stock: 10 }] })
        : of({ data: [{ id: 7, productId: 1, quantity: 2 }] }),
    );

    const response = await graphql(
      '{ products { name stock } orders { id quantity } }',
    ).expect(200);

    expect(response.body).toEqual({
      data: {
        products: [{ name: 'Laptop', stock: 10 }],
        orders: [{ id: '7', quantity: 2 }],
      },
    });
  });

  it('reports an unknown order', async () => {
    get.mockReturnValue(throwError(() => ({ response: { status: 404 } })));

    const response = await graphql('{ orderById(id: "999") { id } }').expect(
      200,
    );

    expect(response.body).toMatchObject({
      data: { orderById: null },
      errors: [{ message: 'Order 999 not found' }],
    });
  });

  it('refuses a field that does not exist: 400', async () => {
    await graphql('{ products { secret } }').expect(400);

    expect(get).not.toHaveBeenCalled();
  });
});
