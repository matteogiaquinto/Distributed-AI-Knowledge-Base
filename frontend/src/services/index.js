import { demoService } from './demo.js'

export const isDemo = import.meta.env.VITE_DATA_MODE !== 'api'
const BASE_URL = (import.meta.env.VITE_API_BASE_URL || '').replace(/\/$/, '')

async function parse(response) {
  if (!response.ok) {
    const detail = await response.json().catch(() => ({}))
    const message = detail.error || `Le service a répondu avec une erreur (${response.status}).`
    throw new Error(detail.version_id ? `${message} Identifiant : ${detail.version_id}` : message)
  }
  return response.json()
}

// Le mode API utilise les routes exposées par les nœuds Elixir.
const apiService = {
  async list() {
    const result = await parse(await fetch(`${BASE_URL}/api/documents`))
    if (!Array.isArray(result.documents)) throw new Error('Liste de documents invalide.')
    return result
  },
  async ask(question) {
    const result = await parse(await fetch(`${BASE_URL}/api/ask`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ question }) }))
    if (typeof result.answer !== 'string' || !Array.isArray(result.sources)) throw new Error('Réponse du service invalide.')
    return result
  },
  async upload(file) {
    const body = new FormData()
    body.append('file', file)
    const result = await parse(await fetch(`${BASE_URL}/api/documents`, { method: 'POST', body }))
    if (typeof result.id !== 'string' || typeof result.name !== 'string') throw new Error('Réponse de dépôt invalide.')
    return result
  },
}

export const service = isDemo ? demoService : apiService
