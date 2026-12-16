// Données de démonstration entièrement locales : aucun backend ni modèle n'est appelé.
export const exampleDocuments = [
  { id: 'demo-1', name: 'conges-et-absences.txt', label: 'Vie d’équipe', text: 'Les demandes de congé sont transmises à la personne responsable au moins trois semaines avant le départ prévu. Les absences imprévues sont signalées dès que possible.', demo: true },
  { id: 'demo-2', name: 'teletravail.txt', label: 'Organisation', text: 'Le télétravail est possible jusqu’à deux jours par semaine, sous réserve de coordination avec l’équipe. Le mardi est réservé aux rencontres en présentiel.', demo: true },
  { id: 'demo-3', name: 'accueil-nouveaux-membres.txt', label: 'Équipe', text: 'Lors de son arrivée, chaque nouveau membre reçoit un accès aux outils partagés et un rendez-vous d’accueil avec son référent pendant sa première semaine.', demo: true },
]

const normalize = value => value.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase()
const ignored = new Set(['quel', 'quelle', 'quels', 'quelles', 'comment', 'combien', 'est', 'les', 'des', 'une', 'pour', 'dans', 'avec', 'est', 'que', 'sont', 'nous', 'peut', 'faire', 'quoi', 'notre', 'plus', 'avoir', 'jours', 'demande'])

function score(document, question) {
  const words = [...new Set(normalize(question).match(/[a-z0-9]{3,}/g) || [])].filter(word => !ignored.has(word))
  const haystack = normalize(`${document.name} ${document.text}`)
  return words.reduce((sum, word) => sum + (haystack.includes(word.slice(0, Math.max(4, word.length - 1))) ? 1 : 0), 0)
}

export const demoService = {
  async ask(question, documents) {
    await new Promise(resolve => setTimeout(resolve, 450))
    const matches = documents.map(document => ({ document, score: score(document, question) })).filter(item => item.score > 0).sort((a, b) => b.score - a.score).slice(0, 3)
    if (!matches.length) return { answer: 'Aucun extrait ne correspond aux mots de votre question dans les documents de démonstration. Essayez une formulation plus précise ou ajoutez un fichier texte.', sources: [] }
    return { answer: 'Voici les extraits correspondants trouvés dans les documents de démonstration. Cette réponse est une simple sélection locale, sans modèle de langage.', sources: matches.map(({ document }) => ({ id: document.id, title: document.name, excerpt: document.text.slice(0, 360), label: document.label || 'Document ajouté' })) }
  },
  async upload(file) {
    const bytes = await file.arrayBuffer()
    let text
    try { text = new TextDecoder('utf-8', { fatal: true }).decode(bytes) } catch { throw new Error('Ce fichier ne semble pas être encodé en UTF-8.') }
    if (!text.trim()) throw new Error('Ce fichier est vide. Choisissez un fichier texte contenant du contenu.')
    return { id: crypto.randomUUID(), name: file.name, text, label: 'Ajouté localement', demo: false }
  },
}
