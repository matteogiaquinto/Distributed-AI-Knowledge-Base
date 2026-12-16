import React, { useEffect, useRef, useState } from 'react'
import { ArrowRight, ArrowUp, Check, FileText, Menu, MessageSquare, Paperclip, Plus, X, Leaf, ChevronRight } from 'lucide-react'
import { exampleDocuments } from './services/demo.js'
import { isDemo, service } from './services/index.js'

const suggestions = ['Combien de jours de télétravail par semaine ?', 'Comment demander des congés ?', 'Que prévoit l’accueil des nouveaux membres ?']

function Brand() {
  return <div className="brand"><span className="brand-mark" aria-hidden="true"><Leaf size={18} strokeWidth={2.2}/></span><span>Base documentaire</span></div>
}

function Sidebar({ view, setView, newChat, mobileOpen, setMobileOpen }) {
  const choose = (next) => { setView(next); setMobileOpen(false) }
  return <>
    {mobileOpen && <button className="scrim" aria-label="Fermer le menu" onClick={() => setMobileOpen(false)} />}
    <aside className={`sidebar ${mobileOpen ? 'sidebar-open' : ''}`} aria-label="Navigation principale">
      <div className="sidebar-top"><Brand/><button className="icon-button close-menu" aria-label="Fermer le menu" onClick={() => setMobileOpen(false)}><X size={18}/></button></div>
      <button className="new-chat" onClick={() => { newChat(); setMobileOpen(false) }}><Plus size={18}/><span>Nouvelle conversation</span></button>
      <div className="nav-label">ESPACE DE TRAVAIL</div>
      <nav className="navigation">
        <button className={`nav-item ${view === 'chat' ? 'active' : ''}`} onClick={() => choose('chat')} aria-current={view === 'chat' ? 'page' : undefined}><MessageSquare size={17}/><span>Conversation</span></button>
        <button className={`nav-item ${view === 'documents' ? 'active' : ''}`} onClick={() => choose('documents')} aria-current={view === 'documents' ? 'page' : undefined}><FileText size={17}/><span>Documents</span></button>
      </nav>
      <div className="sidebar-bottom"><div className="workspace-avatar">D</div><div><strong>Espace documentaire</strong><span>{isDemo ? 'Espace de démonstration' : 'Base distribuée'}</span></div></div>
    </aside>
  </>
}

function Header({ view, onMenu }) {
  return <header className="topbar"><div className="topbar-title"><button className="icon-button menu-toggle" onClick={onMenu} aria-label="Ouvrir le menu"><Menu size={19}/></button><span>{view === 'chat' ? 'Assistant documentaire' : 'Documents'}</span></div><span className="demo-indicator"><span className="demo-dot"/>{isDemo ? 'Mode démonstration' : 'Mode API'}</span></header>
}

function SourcesPanel({ sources, selected, onSelect, compact = false }) {
  return <aside className={`sources-panel ${compact ? 'compact-sources' : ''}`} aria-label="Sources de la réponse">
    <div className="sources-heading"><h2>Sources</h2><span>{sources.length ? String(sources.length).padStart(2, '0') : ''}</span></div>
    {sources.length === 0 ? <div className="sources-empty"><span className="source-icon"><FileText size={19}/></span><strong>Les sources, ici.</strong><p>Les extraits utilisés dans une réponse apparaîtront dans cet espace.</p></div> : <div className="source-list"><p className="sources-intro">Extraits associés à la dernière réponse</p>{sources.map((source, index) => <button key={source.id || index} className={`source-row ${selected === index ? 'source-selected' : ''}`} onClick={() => onSelect(index)}><span className="source-row-icon"><FileText size={16}/></span><span className="source-copy"><strong>{source.title}</strong><small>{source.label || 'Document'}</small>{selected === index && <span className="source-excerpt">{source.excerpt}</span>}</span><ChevronRight className="source-chevron" size={15}/></button>)}</div>}
    <div className="source-footer">{isDemo ? 'Extraits de démonstration' : 'Sources fournies par le service'}</div>
  </aside>
}

function Welcome({ onSuggestion }) {
  return <div className="welcome"><div className="welcome-inner"><div className="welcome-mark"><Leaf size={22} strokeWidth={1.6}/></div><h1>Qu’aimeriez-vous savoir&nbsp;?</h1><p>Posez une question à vos documents.</p><div className="suggestions" aria-label="Suggestions de questions">{suggestions.map((text, index) => <button key={text} onClick={() => onSuggestion(text)}><span className="suggestion-num">0{index + 1}</span><span>{text}</span><ArrowRight size={17}/></button>)}</div></div></div>
}

function Conversation({ messages, loading, onSource }) {
  return <div className="conversation" aria-live="polite">{messages.map(message => <div key={message.id} className={`message ${message.role}`}>
    <div className="message-avatar">{message.role === 'assistant' ? <Leaf size={17}/> : 'V'}</div><div className="message-content"><div className="message-name">{message.role === 'assistant' ? 'Assistant' : 'Vous'}{message.role === 'assistant' && isDemo && <span> · Démonstration</span>}</div><p>{message.text}</p>{message.sources?.length > 0 && <div className="message-sources">{message.sources.map((source, index) => <button key={source.id || index} onClick={() => onSource(message.sources, index)}><FileText size={13}/>{source.title}</button>)}</div>}</div></div>)}{loading && <div className="message assistant"><div className="message-avatar"><Leaf size={17}/></div><div className="message-content"><div className="message-name">Assistant</div><div className="loading-text"><span className="loading-dot"/> {isDemo ? 'Recherche dans les exemples…' : 'Recherche en cours…'}</div></div></div>}</div>
}

function Composer({ value, setValue, onSubmit, onUpload, loading, inputRef }) {
  return <div className="composer-area"><form className="composer" onSubmit={onSubmit}><button type="button" className="attach-button" onClick={onUpload} aria-label="Ajouter un fichier texte"><Paperclip size={19}/></button><textarea ref={inputRef} rows="1" value={value} onChange={e => setValue(e.target.value)} onKeyDown={e => { if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) { e.preventDefault(); e.currentTarget.form.requestSubmit() } }} placeholder="Posez une question…" aria-label="Votre question"/><button className="send-button" type="submit" disabled={!value.trim() || loading} aria-label="Envoyer la question"><ArrowUp size={19}/></button></form><p className="composer-note">{isDemo ? 'Démonstration locale : aucun modèle ni document du projet n’est connecté.' : 'Vérifiez les réponses à l’aide des documents sources.'}</p></div>
}

function Documents({ documents, onUpload, onRemove }) {
  return <div className="documents-page"><div className="documents-content"><div className="page-kicker">VOTRE ESPACE DE TRAVAIL</div><div className="documents-header"><div><h1>Documents</h1><p>Les ressources disponibles dans cet espace.</p></div><button className="upload-button" onClick={onUpload}><Plus size={17}/> Ajouter un document</button></div><div className="demo-explainer"><span className="demo-dot"/><p><strong>Une collection pour explorer.</strong> {isDemo ? 'Ces exemples sont fictifs et distincts du corpus du projet. Vos ajouts restent dans cet onglet.' : 'Documents retrouvés sur les nœuds disponibles.'}</p></div><div className="document-list-head"><span>NOM DU DOCUMENT</span><span>ORIGINE</span></div><div className="document-list">{documents.length ? documents.map(document => <div className="document-row" key={document.id}><span className="document-file"><span className="document-icon"><FileText size={18}/></span><span><strong>{document.name}</strong><small>Fichier texte</small></span></span><span className="document-meta">{document.demo ? 'Exemple fictif' : (isDemo ? 'Cette session' : 'Base distribuée')}</span>{!document.demo && isDemo && <button onClick={() => onRemove(document.id)} className="icon-button remove-doc" aria-label={`Retirer ${document.name} de cette session`}><X size={16}/></button>}</div>) : <p className="empty-list">Aucun document disponible.</p>}</div><div className="document-hint">Formats acceptés : TXT en UTF-8 · 2 Mo maximum</div></div></div>
}

export default function App() {
  const [view, setView] = useState('chat')
  const [mobileOpen, setMobileOpen] = useState(false)
  const [documents, setDocuments] = useState(isDemo ? exampleDocuments : [])
  const [messages, setMessages] = useState([])
  const [sources, setSources] = useState([])
  const [selectedSource, setSelectedSource] = useState(null)
  const [question, setQuestion] = useState('')
  const [loading, setLoading] = useState(false)
  const [notice, setNotice] = useState(null)
  const [mobileSources, setMobileSources] = useState(false)
  const fileRef = useRef(null)
  const inputRef = useRef(null)
  const requestRef = useRef(0)

  useEffect(() => {
    if (isDemo) return
    let active = true
    service.list().then(result => {
      if (!active) return
      setDocuments(result.documents)
      if (result.incomplete) setNotice({ type: 'error', text: 'La liste des documents peut être incomplète : certains nœuds ne répondent pas.' })
    }).catch(() => { if (active) setNotice({ type: 'error', text: 'Impossible de charger les documents.' }) })
    return () => { active = false }
  }, [])

  const newChat = () => { requestRef.current += 1; setMessages([]); setSources([]); setSelectedSource(null); setQuestion(''); setLoading(false); setNotice(null); setView('chat') }
  const selectSource = (nextSources, index) => { setSources(nextSources); setSelectedSource(index); setMobileSources(true) }
  const ask = async (event) => {
    event.preventDefault()
    const text = question.trim()
    if (!text || loading) return
    const requestId = ++requestRef.current
    setQuestion(''); setNotice(null); setLoading(true); setSources([]); setSelectedSource(null)
    setMessages(current => [...current, { id: crypto.randomUUID(), role: 'user', text }])
    try {
      const response = await service.ask(text, documents)
      if (requestId !== requestRef.current) return
      const warning = Array.isArray(response.warnings) && response.warnings.length ? `\n\nAttention : ${response.warnings.join(' ')}` : ''
      setMessages(current => [...current, { id: crypto.randomUUID(), role: 'assistant', text: response.answer + warning, sources: response.sources }])
      setSources(response.sources)
    } catch (error) {
      if (requestId !== requestRef.current) return
      setNotice({ type: 'error', text: `Impossible d’obtenir une réponse. ${error.message || 'Veuillez réessayer.'}` })
    } finally { if (requestId === requestRef.current) setLoading(false) }
  }
  const upload = async event => {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return
    setNotice(null)
    if (!file.name.toLowerCase().endsWith('.txt')) { setNotice({ type: 'error', text: 'Choisissez un fichier au format .txt.' }); return }
    if (file.size > 2 * 1024 * 1024) { setNotice({ type: 'error', text: 'Le fichier dépasse la limite de 2 Mo.' }); return }
    try { const result = await service.upload(file); setDocuments(current => [...current, result]); setNotice({ type: 'success', text: isDemo ? `« ${file.name} » a été ajouté dans cet onglet uniquement.` : `« ${file.name} » a été envoyé.` }) } catch (error) { setNotice({ type: 'error', text: error.message || 'Impossible d’ajouter ce fichier.' }) }
  }
  return <div className="app-shell"><Sidebar view={view} setView={setView} newChat={newChat} mobileOpen={mobileOpen} setMobileOpen={setMobileOpen}/><div className="workspace"><Header view={view} onMenu={() => setMobileOpen(true)}/><input ref={fileRef} className="visually-hidden" type="file" accept=".txt,text/plain" onChange={upload}/>{notice && <div role={notice.type === 'error' ? 'alert' : 'status'} className={`notice ${notice.type}`}><span>{notice.type === 'success' ? <Check size={16}/> : '!'}</span>{notice.text}<button className="icon-button" onClick={() => setNotice(null)} aria-label="Fermer le message"><X size={15}/></button></div>}{view === 'chat' ? <div className="chat-layout"><main className="chat-main">{messages.length === 0 ? <Welcome onSuggestion={text => { setQuestion(text); inputRef.current?.focus() }}/> : <Conversation messages={messages} loading={loading} onSource={selectSource}/>}<Composer value={question} setValue={setQuestion} onSubmit={ask} onUpload={() => fileRef.current?.click()} loading={loading} inputRef={inputRef}/></main><SourcesPanel sources={sources} selected={selectedSource} onSelect={setSelectedSource}/>{sources.length > 0 && <button className="mobile-sources-trigger" onClick={() => setMobileSources(true)}><FileText size={16}/> Voir les sources ({sources.length})</button>}</div> : <Documents documents={documents} onUpload={() => fileRef.current?.click()} onRemove={id => setDocuments(current => current.filter(document => document.id !== id))}/>}</div>{mobileSources && <div className="mobile-source-layer"><button className="scrim" onClick={() => setMobileSources(false)} aria-label="Fermer les sources"/><div className="mobile-source-sheet"><button className="icon-button mobile-source-close" onClick={() => setMobileSources(false)} aria-label="Fermer les sources"><X size={20}/></button><SourcesPanel sources={sources} selected={selectedSource} onSelect={setSelectedSource} compact/></div></div>}</div>
}
