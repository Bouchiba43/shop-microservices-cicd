import { NotFoundException } from '@nestjs/common';
import { Repository } from 'typeorm';
import { Product } from './product.entity';
import { ProductsService } from './products.service';

describe('ProductsService', () => {
  const dto = { name: 'Laptop', price: 1200, stock: 10 };
  const repository = {
    create: jest.fn(),
    save: jest.fn(),
    find: jest.fn(),
    findOneBy: jest.fn(),
    remove: jest.fn(),
  };
  const service = new ProductsService(
    repository as unknown as Repository<Product>,
  );
  let product: Product;

  beforeEach(() => {
    jest.resetAllMocks();
    product = { id: 1, ...dto };
  });

  it('creates and saves a product from the input', async () => {
    repository.create.mockReturnValue(dto);
    repository.save.mockResolvedValue(product);

    await expect(service.create(dto)).resolves.toEqual(product);
    expect(repository.create).toHaveBeenCalledWith(dto);
    expect(repository.save).toHaveBeenCalledWith(dto);
  });

  it('lists all products', async () => {
    repository.find.mockResolvedValue([product]);

    await expect(service.findAll()).resolves.toEqual([product]);
  });

  it('updates the requested fields and preserves the other fields', async () => {
    const updated = { ...product, price: 1400 };
    repository.findOneBy.mockResolvedValue(product);
    repository.save.mockResolvedValue(updated);

    await expect(service.update(1, { price: 1400 })).resolves.toEqual(updated);
    expect(repository.findOneBy).toHaveBeenCalledWith({ id: 1 });
    expect(repository.save).toHaveBeenCalledWith(updated);
  });

  it('removes an existing product', async () => {
    repository.findOneBy.mockResolvedValue(product);
    repository.remove.mockResolvedValue(product);

    await service.remove(1);

    expect(repository.findOneBy).toHaveBeenCalledWith({ id: 1 });
    expect(repository.remove).toHaveBeenCalledWith(product);
  });

  it('throws a not-found error for an unknown product', async () => {
    repository.findOneBy.mockResolvedValue(null);

    await expect(service.findOne(999)).rejects.toThrow(NotFoundException);
    expect(repository.findOneBy).toHaveBeenCalledWith({ id: 999 });
  });
});
