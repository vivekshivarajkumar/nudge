import test from 'node:test';
import assert from 'node:assert/strict';
import { stickers } from '../src/stickers.js';

test('only public catalog and immutable packs can be read',async()=>{
  const zip='stickers/'+'a'.repeat(64)+'.zip';
  const bucket={async get(key){
    assert.ok(['stickers/catalog.json',zip].includes(key));
    return {body:'test',size:4};
  }};
  for(const path of ['/stickers/../latest','/stickers/private','/stickers/bad.zip']){
    assert.equal((await stickers(path,bucket)).status,404);
  }
  const index=await stickers('/stickers/catalog.json',bucket);
  assert.equal(index.headers.get('cache-control'),'no-cache');
  const pack=await stickers('/'+zip,bucket);
  assert.match(pack.headers.get('cache-control'),/immutable/);
  assert.equal(await pack.text(),'test');
  assert.equal((await stickers('/'+zip,{get:async()=>null})).status,404);
});
