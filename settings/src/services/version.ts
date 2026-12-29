import metadata from '../../package.json'
const [base,stage]=metadata.version.split('-')
const [channel,number]=stage?.split('.')??[]
const label:Record<string,string>={alpha:'Alpha',beta:'Beta',rc:'RC'}
export const displayVersion='V'+base+(stage?' '+label[channel]+' '+number:'')
