import { HttpService } from '@nestjs/axios';
import { Controller, Get, ServiceUnavailableException } from '@nestjs/common';
import { firstValueFrom } from 'rxjs';

/** Health of the whole application: the gateway exposes it as /health. */
@Controller('health')
export class HealthController {
  private readonly services = {
    catalog: process.env.CATALOG_URL ?? 'http://localhost:3001',
    order: process.env.ORDER_URL ?? 'http://localhost:3002',
    stock: process.env.STOCK_URL ?? 'http://localhost:3003',
    notification: process.env.NOTIFICATION_URL ?? 'http://localhost:3004',
  };

  constructor(private readonly http: HttpService) {}

  @Get()
  async check(): Promise<string> {
    const results = await Promise.all(
      Object.entries(this.services).map(async ([name, url]) => ({
        name,
        healthy: await this.isHealthy(url),
      })),
    );

    const down = results.filter((r) => !r.healthy).map((r) => r.name);
    if (down.length > 0) {
      throw new ServiceUnavailableException(`Unavailable: ${down.join(', ')}`);
    }
    return 'OK';
  }

  private async isHealthy(url: string): Promise<boolean> {
    try {
      await firstValueFrom(this.http.get(`${url}/health`, { timeout: 2000 }));
      return true;
    } catch {
      return false;
    }
  }
}
