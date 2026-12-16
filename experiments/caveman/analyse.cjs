// Recomputes the benchmark tables from raw, inspectable observations.
const fs = require('fs'), path = require('path'), zlib = require('zlib')
const root = path.resolve(__dirname, '../..'), results = path.join(__dirname, 'results')
const read = name => JSON.parse(fs.readFileSync(path.join(results, name), 'utf8'))
const answers = read('answers.json').results, review = read('manual_review.json').assessments
const storage = read('storage.json')
const text = fs.readFileSync(path.join(root, 'corpus/evaluation.md'), 'utf8')
const questions = [...text.matchAll(/^(\d+)\. \*\*(.+?)\*\*\s*\n\s*Attendu : (.+?)\s*\n\s*Sources(?: contextuelles)? : (.+?)(?:\n\n|$)/gms)]
  .filter(x => +x[1] <= 29).map(x => ({number:+x[1], paths:[...x[4].matchAll(/`documents\/([^`]+)`/g)].map(m=>m[1])}))
if (questions.length !== 29 || answers.length !== 58 || review.length !== 29) throw Error('Échantillon incomplet')
const pct = (a,b) => Math.round(a/b*1000)/10
const metrics = {}
for (const arm of ['normal','caveman']) {
  const rows = answers.filter(r => r.arm === arm)
  if (rows.length !== 29 || rows.some(r => r.error || r.warnings?.length)) throw Error(`Réponses incomplètes : ${arm}`)
  const snapshot = read(`${arm}_snapshot.json`).records
  const byName = new Map()
  for (const r of snapshot) {
    if (!byName.has(r.name)) byName.set(r.name, [])
    byName.get(r.name).push(r)
  }
  if (byName.size !== 24 || [...byName.values()].some(c => c.length !== 2 || c[0].id !== c[1].id || c[0].text !== c[1].text || c[0].node === c[1].node)) throw Error(`Copies invalides : ${arm}`)
  const unique = [...byName.values()].map(c=>c[0])
  if (arm === 'normal') for (const r of unique) {
    if (r.text !== fs.readFileSync(path.join(root, 'corpus/documents', r.name),'utf8')) throw Error(`Original modifié : ${r.name}`)
  }
  const sourceRows = rows.filter(r=>r.number <= 25)
  const coverage = sourceRows.map(r=>{
    const required = questions.find(q=>q.number===r.number).paths
    const got = r.sources.map(s=>s.title)
    return {number:r.number, required, got, all:required.every(x=>got.includes(x)), any:required.some(x=>got.includes(x))}
  })
  const durations = rows.map(r=>r.elapsed_seconds).sort((a,b)=>a-b)
  metrics[arm] = {documents:unique.length, copies:snapshot.length,
    text_bytes:unique.reduce((s,r)=>s+r.text_bytes,0),
    gzip_bytes:unique.reduce((s,r)=>s+zlib.gzipSync(Buffer.from(r.text,'utf8')).length,0),
    payload_bytes_unique:unique.reduce((s,r)=>s+r.payload_bytes,0),
    chunk_count:unique.reduce((s,r)=>s+r.chunk_count,0),
    dets_file_bytes:storage[arm].reduce((a,b)=>a+b,0),
    sources_all:coverage.filter(c=>c.all).length, sources_any:coverage.filter(c=>c.any).length,
    answer_correct:review.reduce((s,r)=>s+r[arm],0), median_seconds:durations[14], coverage}
}
const paired = {both:0,normal_only:0,caveman_only:0,neither:0}
for (const r of review) paired[r.normal ? (r.caveman ? 'both' : 'normal_only') : (r.caveman ? 'caveman_only' : 'neither')]++
const output = {metrics, paired, reductions:{text_pct:pct(metrics.normal.text_bytes-metrics.caveman.text_bytes,metrics.normal.text_bytes),
  payload_pct:pct(metrics.normal.payload_bytes_unique-metrics.caveman.payload_bytes_unique,metrics.normal.payload_bytes_unique),
  dets_pct:pct(metrics.normal.dets_file_bytes-metrics.caveman.dets_file_bytes,metrics.normal.dets_file_bytes)}}
fs.writeFileSync(path.join(results,'summary.json'),JSON.stringify(output,null,2)+'\n')
console.log(JSON.stringify(output,null,2))
