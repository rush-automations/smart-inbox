const { sign } = require('node:crypto');
const { readFileSync } = require('node:fs');

const appID = '6845576716';
const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');

async function main() {
  const { KEY_ID, ISSUER_ID, KEY_P8 } = process.env;
  if (!KEY_ID || !ISSUER_ID || !KEY_P8) throw new Error('App Store Connect credentials are required.');
  const now = Math.floor(Date.now() / 1000);
  const payload = `${encode({ alg: 'ES256', kid: KEY_ID, typ: 'JWT' })}.${encode({ iss: ISSUER_ID, iat: now, exp: now + 300, aud: 'appstoreconnect-v1' })}`;
  const signature = sign('sha256', Buffer.from(payload), { key: KEY_P8, dsaEncoding: 'ieee-p1363' }).toString('base64url');
  const token = `${payload}.${signature}`;
  async function api(path, method = 'GET', data) {
    const response = await fetch(`https://api.appstoreconnect.apple.com${path}`, {
      method,
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      ...(data ? { body: JSON.stringify({ data }) } : {}),
      signal: AbortSignal.timeout(30000),
    });
    const result = await response.json();
    if (!response.ok) throw new Error(`${method} ${path}: HTTP ${response.status}: ${JSON.stringify(result.errors)}`);
    return result;
  }
  const app = (await api(`/v1/apps/${appID}`)).data;
  if (app.attributes.bundleId !== 'smartinbox') throw new Error('Unexpected app bundle ID.');
  console.log(JSON.stringify({ app: { id: app.id, name: app.attributes.name, bundleId: app.attributes.bundleId } }));
  const params = new URLSearchParams({
    'filter[app]': appID,
    limit: '6',
    sort: '-uploadedDate',
    include: 'preReleaseVersion,buildBetaDetail,betaGroups',
    'fields[builds]': 'version,processingState,preReleaseVersion,buildBetaDetail,betaGroups',
    'fields[preReleaseVersions]': 'version,platform',
    'fields[buildBetaDetails]': 'internalBuildState,externalBuildState',
    'fields[betaGroups]': 'isInternalGroup,hasAccessToAllBuilds',
  });
  const recent = await api(`/v1/builds?${params}`);
  const included = new Map((recent.included || []).map(item => [`${item.type}/${item.id}`, item.attributes]));
  const attributes = link => link && included.get(`${link.type}/${link.id}`);
  console.log(JSON.stringify({ recentBuilds: recent.data.map(build => ({
    buildNumber: build.attributes.version,
    processingState: build.attributes.processingState,
    version: attributes(build.relationships?.preReleaseVersion?.data),
    testFlight: attributes(build.relationships?.buildBetaDetail?.data),
    internalGroups: (build.relationships?.betaGroups?.data || []).filter(group => attributes(group)?.isInternalGroup).length,
  })) }));
  const versions = (await api(`/v1/apps/${appID}/appStoreVersions?limit=50`)).data;
  for (const version of versions) {
    console.log(JSON.stringify({ version: { id: version.id, ...version.attributes } }));
    const detail = (await api(`/v1/appStoreVersions/${version.id}/appStoreReviewDetail`)).data;
    // Contact information and demo passwords must never appear in public Actions logs.
    if (detail) {
      console.log(JSON.stringify({ review: { id: detail.id, demoAccountRequired: detail.attributes.demoAccountRequired, notesLength: (detail.attributes.notes || '').length } }));
      const attachments = (await api(`/v1/appStoreReviewDetails/${detail.id}/appStoreReviewAttachments`)).data;
      console.log(JSON.stringify({ attachments: attachments.map(a => ({ id: a.id, fileName: a.attributes.fileName, fileSize: a.attributes.fileSize, assetDeliveryState: a.attributes.assetDeliveryState })) }));
    }
    const build = (await api(`/v1/appStoreVersions/${version.id}/build`)).data;
    console.log(JSON.stringify({ selectedBuild: build ? { id: build.id, ...build.attributes } : null }));
    if (process.env.UPDATE_NOTES === 'true' && version.attributes.platform === 'IOS') {
      if (!detail) throw new Error('Review detail is missing; preserve contact information by configuring it in App Store Connect first.');
      const editable = ['REJECTED', 'METADATA_REJECTED', 'DEVELOPER_REJECTED', 'PREPARE_FOR_SUBMISSION', 'WAITING_FOR_REVIEW'];
      if (!editable.includes(version.attributes.appStoreState)) throw new Error(`Version is not editable: ${version.attributes.appStoreState}`);
      const notes = readFileSync('assets/app-store/review-notes.txt', 'utf8').trim();
      if (notes.length > 4000) throw new Error('Review notes exceed 4000 characters.');
      await api(`/v1/appStoreReviewDetails/${detail.id}`, 'PATCH', { type: 'appStoreReviewDetails', id: detail.id, attributes: { notes, demoAccountRequired: false } });
      const saved = (await api(`/v1/appStoreReviewDetails/${detail.id}`)).data;
      if (saved.attributes.notes !== notes || saved.attributes.demoAccountRequired !== false) throw new Error('Review notes verification failed.');
      console.log('Verified updated iOS review notes. No review submission was created.');
    }
  }
  const submissions = (await api(`/v1/apps/${appID}/reviewSubmissions?limit=50`)).data;
  console.log(JSON.stringify({ submissions: submissions.map(s => ({ id: s.id, ...s.attributes })) }));
}

main().catch(error => { console.error(error.message); process.exitCode = 1; });
