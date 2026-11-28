/** Códigos de error del contrato HTTP. No añadir códigos nuevos: el cliente los conoce. */
export type ErrorCode =
  | "unauthorized"
  | "forbidden"
  | "bad_request"
  | "not_found"
  | "rate_limited"
  | "payload_too_large"
  | "unsupported_media_type"
  | "upstream_error";

const DEFAULT_STATUS: Record<ErrorCode, number> = {
  unauthorized: 401,
  forbidden: 403,
  bad_request: 400,
  not_found: 404,
  rate_limited: 429,
  payload_too_large: 413,
  unsupported_media_type: 415,
  upstream_error: 502,
};

export interface ErrorOptions {
  /** Sobrescribe el estado HTTP por defecto del código. */
  status?: number;
  /** Cabeceras extra (p. ej. `Retry-After`). */
  headers?: Record<string, string>;
}

/**
 * Error de la API. Los mensajes son siempre textos fijos escritos aquí:
 * nunca se copian cuerpos de respuestas externas ni secretos.
 */
export class ApiError extends Error {
  readonly code: ErrorCode;
  readonly status: number;
  readonly headers: Record<string, string>;

  constructor(code: ErrorCode, message: string, options: ErrorOptions = {}) {
    super(message);
    this.name = "ApiError";
    this.code = code;
    this.status = options.status ?? DEFAULT_STATUS[code];
    this.headers = options.headers ?? {};
  }

  toResponse(): Response {
    return errorResponse(this.code, this.message, { status: this.status, headers: this.headers });
  }
}

/** Construye la respuesta de error con la forma `{ error: { code, message } }`. */
export function errorResponse(code: ErrorCode, message: string, options: ErrorOptions = {}): Response {
  const headers = new Headers(options.headers);
  headers.set("Content-Type", "application/json; charset=utf-8");
  headers.set("Cache-Control", "no-store");
  return new Response(JSON.stringify({ error: { code, message } }), {
    status: options.status ?? DEFAULT_STATUS[code],
    headers,
  });
}

export const badRequest = (message: string) => new ApiError("bad_request", message);
export const notFound = (message: string) => new ApiError("not_found", message);
export const forbidden = (message: string) => new ApiError("forbidden", message);
export const upstreamError = (message: string) => new ApiError("upstream_error", message);

export const unauthorized = (message: string) =>
  new ApiError("unauthorized", message, { headers: { "WWW-Authenticate": "Bearer" } });

export const rateLimited = (message: string, retryAfterSeconds: number) =>
  new ApiError("rate_limited", message, {
    headers: { "Retry-After": String(Math.max(1, Math.ceil(retryAfterSeconds))) },
  });
