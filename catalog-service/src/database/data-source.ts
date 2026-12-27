import { DataSourceOptions } from 'typeorm';
import { Product } from '../products/product.entity';
import { CreateProduct1767000000000 } from './migrations/1767000000000-CreateProduct';

export const dataSourceOptions: DataSourceOptions = {
  type: 'postgres',
  host: process.env.DB_HOST ?? 'localhost',
  port: Number(process.env.DB_PORT) || 5432,
  username: process.env.DB_USER ?? 'postgres',
  password: process.env.DB_PASS ?? 'postgres',
  database: process.env.DB_NAME ?? 'tp_microservices',
  entities: [Product],
  migrations: [CreateProduct1767000000000],
  // catalog and order share one database, so each keeps its own history.
  migrationsTableName: 'catalog_migrations',
  synchronize: false,
};
