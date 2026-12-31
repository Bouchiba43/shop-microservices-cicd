import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import request from 'supertest';
import { App } from 'supertest/types';
import { setupApp } from '../src/app.setup';
import { CreateProductDto } from '../src/products/dto/create-product.dto';
import { Product } from '../src/products/product.entity';
import { ProductsController } from '../src/products/products.controller';
import { ProductsService } from '../src/products/products.service';

describe('Catalogue API', () => {
  const input = { name: 'Laptop', price: 1200, stock: 10 };
  const product: Product = { id: 1, ...input };
  let app: INestApplication<App>;
  let products: Product[];

  const repository = {
    count: () => Promise.resolve(products.length),
    create: (dto: CreateProductDto) => ({ ...dto }),
    save: (dto: CreateProductDto) => {
      const saved = { id: products.length + 1, ...dto };
      products.push(saved);
      return Promise.resolve(saved);
    },
    find: () => Promise.resolve(products),
    findOneBy: ({ id }: { id: number }) =>
      Promise.resolve(products.find((item) => item.id === id) ?? null),
  };

  beforeAll(async () => {
    products = [{ ...product }];
    const module = await Test.createTestingModule({
      controllers: [ProductsController],
      providers: [
        ProductsService,
        { provide: getRepositoryToken(Product), useValue: repository },
      ],
    }).compile();

    app = module.createNestApplication();
    setupApp(app);
    await app.init();
  });

  beforeEach(() => {
    products = [{ ...product }];
  });

  afterAll(() => app.close());

  it('GET /products returns the exact product JSON: 200', async () => {
    const response = await request(app.getHttpServer())
      .get('/products')
      .expect(200);

    expect(response.body).toEqual([product]);
  });

  it('POST /products creates a product: 201', async () => {
    const newProduct = { name: 'Mouse', price: 25, stock: 5 };
    const response = await request(app.getHttpServer())
      .post('/products')
      .send(newProduct)
      .expect(201);

    expect(response.body).toEqual({ id: 2, ...newProduct });
    expect(products).toHaveLength(2);
  });

  it('POST /products rejects a negative price: 400', async () => {
    await request(app.getHttpServer())
      .post('/products')
      .send({ ...input, price: -1 })
      .expect(400);

    expect(products).toEqual([product]);
  });

  it('GET /products/:id rejects an unknown product: 404', async () => {
    const response = await request(app.getHttpServer())
      .get('/products/999')
      .expect(404);

    expect(response.body).toMatchObject({ message: 'Product 999 not found' });
  });
});
