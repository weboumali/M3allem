const { test, expect } = require('@playwright/test');
const mockClientSource = "(() => {\n const state = window.__m3allemMock = {\n  user:{id:'e2e-user-001',phone:'+212600000001'},\n  artisan:{id:'e2e-artisan-001',status:'approved',city_id:'city-fes'},\n  dashboard:{\n   generated_at:new Date().toISOString(),\n   artisan:{id:'e2e-artisan-001',display_name:'حرفي اختبار اصطناعي',status:'approved',free_leads_remaining:5,trade:{name_ar:'سباكة'},city:{name_ar:'فاس'}},\n   stats:{pending_offers:1,active_assignments:0,completed_assignments:0,active_subscription:false},\n   coverage:[],\n   offers:[{id:'e2e-offer-001',display_status:'offered',trade_name:'سباكة',request_description:'اختبار إصلاح تسرب اصطناعي',city_name:'فاس',neighborhood_name:'أكدال',offered_at:new Date().toISOString(),expires_at:new Date(Date.now()+1200000).toISOString()}],\n   assignments:[]\n  },\n  calls:[],failDashboard:false,signedOut:false\n };\n const query=(table)=>{\n  const data=table==='artisans'?state.artisan:[];\n  return {select(){return this},eq(){return this},in(){return this},order(){return this},limit(){return this},\n   maybeSingle(){return Promise.resolve({data,error:null})},single(){return Promise.resolve({data,error:null})},\n   then(resolve,reject){return Promise.resolve({data,error:null}).then(resolve,reject)}};\n };\n const client={\n  auth:{\n   getUser:async()=>({data:{user:state.signedOut?null:state.user},error:null}),\n   onAuthStateChange:(callback)=>{queueMicrotask(()=>callback('INITIAL_SESSION',state.signedOut?null:{user:state.user}));return {data:{subscription:{unsubscribe(){}}}}},\n   signOut:async()=>{state.signedOut=true;return {error:null}}\n  },\n  from:query,\n  rpc:async(name,args)=>{\n   state.calls.push({name,args});\n   if(name==='get_my_artisan_dashboard') return state.failDashboard?{data:null,error:{message:'synthetic failure'}}:{data:JSON.parse(JSON.stringify(state.dashboard)),error:null};\n   if(name==='accept_lead_offer'){\n    state.dashboard.offers=state.dashboard.offers.map(o=>({...o,display_status:'accepted'}));\n    state.dashboard.assignments=[{id:'e2e-assignment-001',status:'assigned',trade_name:'سباكة',request_description:'اختبار إصلاح تسرب اصطناعي',city_name:'فاس',neighborhood_name:'أكدال',assigned_at:new Date().toISOString(),customer_name:'عميل اختبار اصطناعي',customer_phone_e164:'+19999999999'}];\n    state.dashboard.stats.pending_offers=0;state.dashboard.stats.active_assignments=1;state.dashboard.artisan.free_leads_remaining=4;\n    return {data:'e2e-assignment-001',error:null};\n   }\n   if(name==='reject_lead_offer'){state.dashboard.offers=state.dashboard.offers.map(o=>({...o,display_status:'rejected'}));state.dashboard.stats.pending_offers=0;return {data:null,error:null}}\n   if(name==='update_assignment_status'){\n    state.dashboard.assignments=state.dashboard.assignments.map(a=>({...a,status:args.p_new_status}));\n    if(args.p_new_status==='completed'){state.dashboard.stats.active_assignments=0;state.dashboard.stats.completed_assignments=1}\n    return {data:null,error:null};\n   }\n   return {data:null,error:null};\n  }\n };\n window.supabase={createClient:()=>client};\n})();";
test.beforeEach(async ({page})=>{
 await page.route('**/supabase-js@2**',route=>route.fulfill({status:200,contentType:'application/javascript',body:mockClientSource}));
 await page.route('https://fonts.googleapis.com/**',route=>route.abort());
 await page.route('https://fonts.gstatic.com/**',route=>route.abort());
 await page.route('https://cdnjs.cloudflare.com/**',route=>route.abort());
});
async function openDashboard(page){
 await page.goto('/');
 await page.getByRole('tab',{name:/حرفي/}).click();
 await expect(page.locator('#artisanDashboardContent')).toBeVisible();
 await expect(page.locator('#artisanDashboardWelcome')).toContainText('حرفي اختبار اصطناعي');
}
test('accept offer, protect contact, and complete assignment',async({page})=>{
 await openDashboard(page);
 await expect(page.locator('#artisanStatOffers')).toHaveText('1');
 await expect(page.locator('#artisanDashboardOffers')).not.toContainText('+19999999999');
 await page.locator('#artisanDashboardOffers').getByRole('button',{name:'قبول العرض',exact:true}).click();
 await expect(page.locator('#artisanDashboardAssignments')).toContainText('+19999999999');
 await expect(page.locator('#artisanStatFreeLeads')).toHaveText('4');
 await page.getByRole('button',{name:'بدء تنفيذ الطلب'}).click();
 await expect(page.locator('#artisanDashboardAssignments')).toContainText('قيد التنفيذ');
 await page.getByRole('button',{name:'تأكيد إتمام الطلب'}).click();
 await expect(page.locator('#artisanStatCompleted')).toHaveText('1');
 await expect.poll(()=>page.evaluate(()=>window.__m3allemMock.calls.filter(c=>c.name==='accept_lead_offer').length)).toBe(1);
});
test('reject offer and reload server state',async({page})=>{
 await openDashboard(page);
 await page.locator('#artisanDashboardOffers').getByRole('button',{name:'رفض العرض',exact:true}).click();
 await expect(page.locator('#artisanDashboardOffers')).toContainText('رفضت العرض');
 await expect(page.locator('#artisanStatOffers')).toHaveText('0');
 await expect.poll(()=>page.evaluate(()=>window.__m3allemMock.calls.some(c=>c.name==='reject_lead_offer'))).toBe(true);
});
test('shows server error instead of fabricated data',async({page})=>{
 await openDashboard(page);
 await page.evaluate(()=>{window.__m3allemMock.failDashboard=true});
 await page.locator('#artisanDashboardRefreshBtn').click();
 await expect(page.locator('#artisanDashboardStatus')).toContainText('لم نعرض بيانات غير مؤكدة');
 await expect(page.locator('#artisanDashboardContent')).toBeHidden();
});
test('signs out and hides dashboard',async({page})=>{
 await openDashboard(page);
 await page.locator('#artisanDashboardSignOutBtn').click();
 await expect(page.locator('#artisanDashboardContent')).toBeHidden();
 await expect(page.locator('#artisanAuthPhoneStep')).toBeVisible();
});
