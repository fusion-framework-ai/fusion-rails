// Basic auth in front of guides.fusionrails.org until the guides go public; delete this file then.
export default {
  async fetch(request, env) {
    const expected = "Basic " + btoa(`${env.GUIDES_USER}:${env.GUIDES_PASSWORD}`)
    if (!env.GUIDES_USER || request.headers.get("Authorization") !== expected) {
      return new Response("Authentication required", {
        status: 401,
        headers: { "WWW-Authenticate": 'Basic realm="Fusion Rails Guides"' }
      })
    }
    return env.ASSETS.fetch(request)
  }
}
