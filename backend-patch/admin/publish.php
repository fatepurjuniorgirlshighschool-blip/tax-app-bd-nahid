<?php
require_once __DIR__.'/_init.php';require_admin();csrf_check();
$tables=[
 'publications'=>"SELECT id,title,type,year_label,content_mode,version,is_active,updated_at,pdf_original_name,pdf_size,pdf_sha256,pdf_version,(pdf_file IS NOT NULL AND pdf_file<>'') AS pdf_available FROM publications WHERE is_active=1 ORDER BY id",
 'sections'=>'SELECT id,publication_id,parent_id,section_no,title,content_html,tags,sort_order,status,version,updated_at FROM sections ORDER BY id',
 'calculator_rules'=>'SELECT id,rule_key,title,payload_json,version,is_active,updated_at FROM calculator_rules ORDER BY id'
];
$conn->begin_transaction();
try{
 foreach($tables as $module=>$sql){$res=$conn->query($sql);$rows=[];while($r=$res->fetch_assoc())$rows[]=$r;$json=json_encode($rows,JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES);$hash=hash('sha256',$json);$s=$conn->prepare('INSERT INTO sync_versions(module_name,current_version,checksum_sha256,published_at) VALUES(?,1,?,NOW()) ON DUPLICATE KEY UPDATE current_version=current_version+1,checksum_sha256=VALUES(checksum_sha256),published_at=NOW()');$s->bind_param('ss',$module,$hash);$s->execute();}
 $itr=$conn->query('SELECT id,tax_year,applicability,general_exemption,female_senior_exemption,third_gender_exemption,disabled_exemption,war_wounded_exemption,disabled_child_extra,min_tax_mode,min_tax_dhaka_chattogram,min_tax_other_city,min_tax_other_area,min_tax_flat,min_tax_new_taxpayer,notes,version,updated_at FROM income_tax_years WHERE is_active=1 ORDER BY tax_year DESC');
 $itrRows=[]; $itc=$conn->prepare('SELECT amount_limit,rate,is_remaining,sort_order FROM income_tax_slabs WHERE tax_year_id=? ORDER BY sort_order,id');
 while($ir=$itr->fetch_assoc()){ $iid=(int)$ir['id']; $itc->bind_param('i',$iid); $itc->execute(); $irs=$itc->get_result(); $ir['slabs']=[]; while($is=$irs->fetch_assoc())$ir['slabs'][]=$is; $itrRows[]=$ir; }
 $itJson=json_encode($itrRows,JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES); $itHash=hash('sha256',$itJson); $itModule='income_tax_rules';
 $itSync=$conn->prepare('INSERT INTO sync_versions(module_name,current_version,checksum_sha256,published_at) VALUES(?,1,?,NOW()) ON DUPLICATE KEY UPDATE current_version=current_version+1,checksum_sha256=VALUES(checksum_sha256),published_at=NOW()');
 $itSync->bind_param('ss',$itModule,$itHash); $itSync->execute();
 foreach(['tax_rates'=>'tax_rate','surcharges'=>'surcharge','audit'=>'audit'] as $module=>$type){
  $s=$conn->prepare('SELECT id,tax_year,title,description,sort_order,version,updated_at FROM reference_sets WHERE module_type=? AND is_published=1 ORDER BY id');
  $s->bind_param('s',$type);$s->execute();$res=$s->get_result();$rows=[];
  while($r=$res->fetch_assoc()){$rid=(int)$r['id'];$c=$conn->prepare('SELECT table_title,columns_json,rows_json,sort_order FROM reference_tables WHERE reference_set_id=? ORDER BY sort_order,id');$c->bind_param('i',$rid);$c->execute();$tr=$c->get_result();$children=[];while($t=$tr->fetch_assoc())$children[]=$t;$r['tables']=$children;$rows[]=$r;}
  $json=json_encode($rows,JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES);$hash=hash('sha256',$json);
  $u=$conn->prepare('INSERT INTO sync_versions(module_name,current_version,checksum_sha256,published_at) VALUES(?,1,?,NOW()) ON DUPLICATE KEY UPDATE current_version=current_version+1,checksum_sha256=VALUES(checksum_sha256),published_at=NOW()');$u->bind_param('ss',$module,$hash);$u->execute();
 }
 $gp=$conn->query('SELECT id,business_type,rate,version,sort_order,updated_at FROM gp_rates WHERE is_published=1 ORDER BY sort_order,id');$gpRows=[];while($r=$gp->fetch_assoc())$gpRows[]=$r;
 $gpJson=json_encode($gpRows,JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES);$gpHash=hash('sha256',$gpJson);$gpModule='gp_rates';
 $gpSync=$conn->prepare('INSERT INTO sync_versions(module_name,current_version,checksum_sha256,published_at) VALUES(?,1,?,NOW()) ON DUPLICATE KEY UPDATE current_version=current_version+1,checksum_sha256=VALUES(checksum_sha256),published_at=NOW()');$gpSync->bind_param('ss',$gpModule,$gpHash);$gpSync->execute();
 $conn->commit();flash('প্রকাশনা সফল হয়েছে। সব মডিউলের Version ও SHA-256 আপডেট হয়েছে।');
}catch(Throwable $e){$conn->rollback();flash('Publish ব্যর্থ: '.$e->getMessage(),'danger');}
header('Location: index.php');exit;