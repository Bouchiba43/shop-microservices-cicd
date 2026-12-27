import { Controller, Get, Header } from '@nestjs/common';
import { NextFunction, Request, Response } from 'express';
import { collectDefaultMetrics, Histogram, register } from 'prom-client';

collectDefaultMetrics();

const duration = new Histogram({
  name: 'http_request_duration_seconds',
  help: 'Duration of HTTP requests',
  labelNames: ['method', 'route', 'status'],
  buckets: [0.0025, 0.005, 0.01, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
});

/** Middleware that records every request except health checks and scrapes. */
export function measureRequests(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  const path = req.path;
  if (path === '/health' || path === '/metrics') {
    return next();
  }
  const stop = duration.startTimer({ method: req.method });
  res.on('finish', () => {
    // The route pattern (/orders/:id), never the real URL: each different label
    // value creates a new series in Prometheus.
    const route = (req.route as { path?: string } | undefined)?.path;
    stop({ route: route ?? 'unknown', status: res.statusCode });
  });
  next();
}

@Controller('metrics')
export class MetricsController {
  @Get()
  @Header('Content-Type', register.contentType)
  metrics(): Promise<string> {
    return register.metrics();
  }
}
