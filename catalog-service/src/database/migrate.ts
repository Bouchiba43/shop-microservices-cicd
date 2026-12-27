import { DataSource } from 'typeorm';
import { dataSourceOptions } from './data-source';

async function migrate() {
  const dataSource = await new DataSource(dataSourceOptions).initialize();
  try {
    const applied = await dataSource.runMigrations();
    console.log(`catalog-service: ${applied.length} migration(s) applied`);
  } finally {
    await dataSource.destroy();
  }
}

migrate().catch((error) => {
  console.error(error);
  process.exit(1);
});
