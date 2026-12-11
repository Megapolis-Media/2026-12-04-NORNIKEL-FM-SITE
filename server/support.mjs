import { readFile } from 'node:fs/promises'
import { buildSiteAdapter } from './support-adapter.mjs'

const production = process.env.NODE_ENV === 'production'
const siteOrigin = process.env.SUPPORT_SITE_ORIGIN || (production ? 'https://nnr.kd.nornickel.fm' : undefined)
const supportUrl = process.env.SUPPORT_API_URL || 'https://help.megapolis.media/websites'
const keyFile = process.env.SUPPORT_API_KEY_FILE

async function main() {
  if (!siteOrigin || (production && (!keyFile || [siteOrigin, supportUrl].some(value => new URL(value).protocol !== 'https:')))) {
    throw new Error('Invalid support configuration')
  }

  const apiKey = keyFile ? (await readFile(keyFile, 'utf8')).trim() : process.env.SUPPORT_API_KEY?.trim()
  const adapter = await buildSiteAdapter({
    apiKey,
    siteOrigin,
    supportUrl,
    siteName: 'Норникель FM'
  })
  adapter.get('/support-api/status', async () => ({ available: true }))

  if (process.argv[2] === '--register') {
    try {
      const { domain } = await adapter.registerDomain()
      if (domain?.status !== 'healthy' || !domain.verifiedAt) throw new Error('Domain proof failed')
      console.info('Megapolis Support verified the Nornickel FM domain.')
    } finally {
      await adapter.close()
    }
    return
  }

  await adapter.listen({
    host: production ? '0.0.0.0' : '127.0.0.1',
    port: Number(process.env.SUPPORT_BRIDGE_PORT || 8081)
  })
}

main().catch(() => {
  console.error('Megapolis Support startup or registration failed. Check the key, canonical origin and signed public route.')
  process.exitCode = 1
})
