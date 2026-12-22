// Exercise a generated offline site or the deployed Pages URL with Edge or Chromium.
const {chromium}=require('playwright-core')
const axe=require('axe-core')
const assert=require('node:assert/strict')
const {pathToFileURL}=require('node:url')
const file=process.argv[2]
const url=file.startsWith('https://')?file:pathToFileURL(file).href
async function test(browser){
  const page=await browser.newPage()
  const errors=[]
  page.setDefaultTimeout(7500)
  page.on('pageerror',err=>errors.push(err.message))
  await page.goto(url)
  await page.waitForSelector('main h1')
  await page.addScriptTag({content:axe.source})
  async function check(name){
    for(const width of [1340,390,320]){
      await page.setViewportSize({width,height:900})
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),name+' overflow '+width)
      if(process.env.PREVIEW_DIR)await page.screenshot({path:process.env.PREVIEW_DIR+'/'+name+width+'.png'})
    }
    const issues=await page.evaluate(async ()=>(await axe.run()).violations.map(v=>[v.id,v.nodes.slice(0,3).map(n=>n.target)]))
    assert.deepEqual(issues,[])
  }
  await check('index')
  await page.keyboard.press('/')
  await page.keyboard.type('encryption')
  await page.getByRole('link',{name:'moi-crypto/unseal',exact:true}).click()
  await page.waitForSelector('article details[open]')
  assert.doesNotMatch(await page.locator('main').innerText(),/Archived for this SDK/)
  assert.match(await page.locator('article').innerText(),/empty bytevector/)
  assert.match(await page.locator('article').innerText(),/Authentication failed/)
  assert.match(await page.getByText('View source ↗').getAttribute('href'),/moi-crypto\/blob\/v0.4.0\/src\/moi-crypto.sls#L/)
  await check('unseal')
  await page.selectOption('select','moi-crypto@0.2.0')
  await page.waitForFunction(()=>document.querySelectorAll('article').length===6)
  assert.match(await page.locator('main').innerText(),/Archived for this SDK/)
  assert(!await page.locator('article').first().innerText().then(s=>s.includes('0.4.0')))
  await page.goto(url+'#moi/ui/button')
  await page.waitForSelector('article details[open]')
  assert.match(await page.locator('article').innerText(),/Optional properties/)
  await page.click('#theme')
  await check('button')
  await page.goto(url+'#moi-forms%400.6.0/dirty%3F')
  await page.waitForSelector('article details[open]')
  assert.match(await page.locator('article').innerText(),/original current/)
  assert.deepEqual(errors,[])
  console.log('PASS reference navigation, search, versions, narrow layouts and axe')
}
;(async()=>{
  const browser=await chromium.launch({executablePath:process.env.CHROME_PATH,headless:true})
  try{await test(browser)}finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1})
