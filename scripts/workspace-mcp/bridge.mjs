import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'
import { fileURLToPath } from 'node:url'
import { chmod, mkdir, readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'
import os from 'node:os'

process.umask(0o077)

const providers = {
  Drive: ['https://drivemcp.googleapis.com/mcp/v1', ['drive.search_files', 'drive.read_file_content', 'drive.get_file']],
  Docs: ['https://docsmcp.googleapis.com/mcp/v1', ['docs.read_doc']],
  Notion: ['https://mcp.notion.com/mcp', ['notion-search', 'notion-fetch']]
}
const input = []
for await (const chunk of process.stdin) input.push(chunk)
const request = JSON.parse(Buffer.concat(input))
const client = new Client({name: 'OpenOats', version: '2'})
const timeout = setTimeout(() => { process.stderr.write('Connection timed out.'); process.exit(1) }, 180000)
try {
  const [endpoint, allowed] = providers[request.provider]
  const root = path.join(os.homedir(), 'Library/Application Support/OpenOats/Connections', request.provider)
  await mkdir(root, {recursive: true, mode: 0o700})
  await chmod(root, 0o700)
  const args = [fileURLToPath(new URL('./node_modules/mcp-remote/dist/proxy.js', import.meta.url)), endpoint]
  if (request.provider !== 'Notion') {
    const config = JSON.parse(await readFile(request.googleConfig, 'utf8'))
    const {client_id, client_secret} = config.installed ?? config.web ?? config
    if (!client_id || !client_secret) throw Error('Choose a Google OAuth client JSON file.')
    const info = path.join(root, 'client.json')
    await writeFile(info, JSON.stringify({client_id, client_secret}), {mode: 0o600})
    const scope = request.provider === 'Drive' ? 'https://www.googleapis.com/auth/drive.readonly' : 'https://www.googleapis.com/auth/documents.readonly'
    args.push('--static-oauth-client-metadata', JSON.stringify({scope}))
    args.push('39651', '--static-oauth-client-info', '@' + info, '--authorize-param', 'access_type=offline')
  }
  const transport = new StdioClientTransport({command:process.execPath, args, stderr:'ignore',
    env:{HOME:os.homedir(), PATH:process.env.PATH, MCP_REMOTE_CONFIG_DIR:root}})
  await client.connect(transport, {timeout:175000})
  let cursor, available = []
  do {
    const page = await client.listTools({cursor})
    available.push(...page.tools.filter(tool => allowed.some(name => {
      const shortName = name.split(/[.-]/).at(-1)
      return [name, shortName, name.replace(/[.-]/g, '_')].includes(tool.name)
    })))
    cursor = page.nextCursor
  } while (cursor)
  if (!available.length) throw Error('This account did not expose any supported read tools.')
  if (!request.tool) {
    process.stdout.write(JSON.stringify(available.map(t=>({name:t.name,description:t.description,schema:t.inputSchema}))))
  } else {
    if (!available.some(t=>t.name===request.tool)) throw Error('This tool is unavailable.')
    const result = await client.callTool({name:request.tool,arguments:request.arguments})
    const content = result.content?.filter(c=>c.type==='text').map(c=>c.text).join('\n') || JSON.stringify(result.structuredContent ?? {})
    if (result.isError) throw Error(content.slice(0,400))
    process.stdout.write(content.slice(0,9000))
  }
} catch (error) {
  process.stderr.write(String(error.message).slice(0,500))
  process.exitCode = 1
} finally {
  clearTimeout(timeout)
  await client.close()
}
