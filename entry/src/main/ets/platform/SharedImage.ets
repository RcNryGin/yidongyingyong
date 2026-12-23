import { Want } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';

export class SharedImageRequest {
  uri: string='';
  error: string='';
  constructor(uri: string='', error: string='') {
    this.uri=uri;
    this.error=error;
  }
}

function isImageType(type: string): boolean {
  if(type.startsWith('image/')||type==='general.image'){return true;}
  if(!type||type.includes('/')){return false;}
  try {
    return uniformTypeDescriptor.getTypeDescriptor(type).belongsTo('general.image');
  } catch (_) {
    return false;
  }
}

function isSharedFile(uri: string, ownBundle: string): boolean {
  const match=/^file:\/\/([a-z0-9_.-]+)\/([^?#]+)(?:[?#].*)?$/i.exec(uri);
  if(!match||match[1].toLowerCase()===ownBundle.toLowerCase()){return false;}
  try {
    const path=decodeURIComponent(match[2]);
    return !path.includes('\\')&&!path.includes('\u0000')&&!path.split('/').includes('..');
  } catch (_) {
    return false;
  }
}

export async function sharedImageFromWant(want: Want, ownBundle: string): Promise<SharedImageRequest | null> {
  if(want.action!=='ohos.want.action.sendData'){return null;}
  let records: systemShare.SharedRecord[]=[];
  if(canIUse('SystemCapability.Collaboration.SystemShare')){
    try {
      records=(await systemShare.getSharedData(want)).getRecords();
    } catch (_) {
      // A standard file share may provide a single URI directly in the Want.
    }
  }
  const files=records.filter((record:systemShare.SharedRecord)=>!!record.uri);
  if(files.length>1){return new SharedImageRequest('','请一次分享一张截图');}
  const uri=records.length?(files[0]?.uri||''):(want.uri||'');
  const type=records.length?(files[0]?.utd||''):(want.type||'');
  if(!isImageType(type)||!isSharedFile(uri,ownBundle)){
    return new SharedImageRequest('','未收到可读取的图片，请从相册分享一张截图');
  }
  return new SharedImageRequest(uri);
}
