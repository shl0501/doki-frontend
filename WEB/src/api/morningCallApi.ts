import { apiFetch } from './client'

export interface ServerMorningCall {
  character_id: number
  hour: number
  minute: number
  timezone: string
  weekdays: number[]
  enabled: boolean
}
export const morningCallApi = {
  list: () => apiFetch<{ schedules: ServerMorningCall[] }>('/api/v1/me/morning-calls', { auth: 'required', cache: 'no-store' }),
  save: (id: string, hour: number, minute: number) =>
    apiFetch<ServerMorningCall>(`/api/v1/characters/${encodeURIComponent(id)}/morning-call`, {
      method: 'PUT', auth: 'required', body: {
        hour, minute, timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
        weekdays: [0, 1, 2, 3, 4, 5, 6], enabled: true,
      },
    }),
  remove: (id: string) => apiFetch<void>(`/api/v1/characters/${encodeURIComponent(id)}/morning-call`, { method: 'DELETE', auth: 'required' }),
}
