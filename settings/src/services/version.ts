import metadata from '../../package.json'
export const displayVersion='V'+metadata.version.split('.').slice(1).join('.')
