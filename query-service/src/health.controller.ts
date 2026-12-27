import { HttpService } from '@nestjs/axios';
import { Controller, Get, ServiceUnavailableException } from '@nestjs/common';
import { Gauge } from 'prom-client';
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

  constructor(private readonly http: HttpService) {
    const findUnhealthy = () => this.findUnhealthy();
    const names = Object.keys(this.services);
    new Gauge({
      name: 'shop_service_up',
      help: '1 when the service answers its health check, 0 otherwise',
      labelNames: ['target'],
      // Checked each time Prometheus reads the metrics.
      async collect() {
        const down = await findUnhealthy();
        names.forEach((name) =>
          this.set({ target: name }, down.includes(name) ? 0 : 1),
        );
      },
    });
  }

  @Get()
  async check(): Promise<string> {
    const down = await this.findUnhealthy();
    if (down.length > 0) {
      throw new ServiceUnavailableException(`Unavailable: ${down.join(', ')}`);
    }
    return 'OK';
  }

  private async findUnhealthy(): Promise<string[]> {
    const results = await Promise.all(
      Object.entries(this.services).map(async ([name, url]) => ({
        name,
        healthy: await this.isHealthy(url),
      })),
    );
    return results.filter((r) => !r.healthy).map((r) => r.name);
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
