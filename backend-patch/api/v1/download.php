<?php
require_once __DIR__ . '/common.php';
$module=$_GET['module']??'';
$since=max(0,(int)($_GET['since_version']??0));
$allowed=['publications','sections','calculator_rules','income_tax_rules','tax_rates','surcharges','gp_rates','audit'];
if(!in_array($module,$allowed,true)) out(['success'=>false,'message'=>'Invalid module'],400);
$s=$conn->prepare('SELECT current_version FROM sync_versions WHERE module_name=?');
$s->bind_param('s',$module);$s->execute();$sync=$s->get_result()->fetch_assoc();
$defaultVersion=in_array($module,['tax_rates','surcharges','gp_rates','income_tax_rules'],true)?0:1;
$currentVersion=(int)($sync['current_version']??$defaultVersion);
if($since >= $currentVersion) out(['success'=>true,'module'=>$module,'version'=>$currentVersion,'since_version'=>$since,'records'=>[],'count'=>0]);
if($module==='income_tax_rules'){
  $res=$conn->query("SELECT y.id,y.tax_year,y.applicability,y.general_exemption,y.female_senior_exemption,y.third_gender_exemption,y.disabled_exemption,y.war_wounded_exemption,y.disabled_child_extra,y.min_tax_mode,y.min_tax_dhaka_chattogram,y.min_tax_other_city,y.min_tax_other_area,y.min_tax_flat,y.min_tax_new_taxpayer,y.notes,y.version,y.updated_at FROM income_tax_years y WHERE y.is_active=1 ORDER BY y.tax_year DESC");
  $items=[];
  $slabs=$conn->prepare('SELECT amount_limit,rate,is_remaining,sort_order FROM income_tax_slabs WHERE tax_year_id=? ORDER BY sort_order,id');
  while($row=$res->fetch_assoc()){
    $id=(int)$row['id']; $slabs->bind_param('i',$id); $slabs->execute(); $sr=$slabs->get_result(); $list=[];
    while($sl=$sr->fetch_assoc()){
      $sl['amount_limit']=$sl['amount_limit']===null?null:(float)$sl['amount_limit'];
      $sl['rate']=(float)$sl['rate']; $sl['is_remaining']=(bool)$sl['is_remaining']; $sl['sort_order']=(int)$sl['sort_order']; $list[]=$sl;
    }
    $row['slabs']=$list;
    foreach(['general_exemption','female_senior_exemption','third_gender_exemption','disabled_exemption','war_wounded_exemption','disabled_child_extra','min_tax_dhaka_chattogram','min_tax_other_city','min_tax_other_area','min_tax_flat','min_tax_new_taxpayer'] as $k){
      $row[$k]=$row[$k]===null?null:(float)$row[$k];
    }
    $row['id']=$id; $row['version']=(int)$row['version']; $items[]=$row;
  }
  out(['success'=>true,'module'=>$module,'version'=>$currentVersion,'since_version'=>$since,'records'=>$items,'count'=>count($items)]);
}
if($module==='gp_rates'){
  $res=$conn->query('SELECT id,business_type,rate,sort_order,version,updated_at FROM gp_rates WHERE is_published=1 ORDER BY sort_order,id');
  $items=[]; while($row=$res->fetch_assoc()){$row['rate']=(float)$row['rate'];$row['sort_order']=(int)$row['sort_order'];$items[]=$row;}
  out(['success'=>true,'module'=>$module,'version'=>$currentVersion,'since_version'=>$since,'records'=>$items,'count'=>count($items)]);
}
if($module==='tax_rates'||$module==='surcharges'||$module==='audit'){
  $type=$module==='tax_rates'?'tax_rate':($module==='surcharges'?'surcharge':'audit');
  $s=$conn->prepare('SELECT id,tax_year,title,description,sort_order,version,updated_at FROM reference_sets WHERE module_type=? AND is_published=1 ORDER BY tax_year DESC,sort_order,id');
  $s->bind_param('s',$type);$s->execute();$res=$s->get_result();$items=[];
  $child=$conn->prepare('SELECT table_title,columns_json,rows_json,sort_order FROM reference_tables WHERE reference_set_id=? ORDER BY sort_order,id');
  while($row=$res->fetch_assoc()){
    $rid=(int)$row['id'];$child->bind_param('i',$rid);$child->execute();$tr=$child->get_result();$tables=[];
    while($t=$tr->fetch_assoc()){$tables[]=['title'=>$t['table_title'],'columns'=>json_decode($t['columns_json'],true)?:[],'rows'=>json_decode($t['rows_json'],true)?:[],'sort_order'=>(int)$t['sort_order']];}
    $row['tables']=$tables;$row['sort_order']=(int)$row['sort_order'];$row['version']=(int)$row['version'];$items[]=$row;
  }
  out(['success'=>true,'module'=>$module,'version'=>$currentVersion,'since_version'=>$since,'records'=>$items,'count'=>count($items)]);
}
$fields=[
 'publications'=>'id,title,type,year_label,content_mode,version,is_active,updated_at,pdf_original_name,pdf_size,pdf_sha256,pdf_version,(pdf_file IS NOT NULL AND pdf_file<>\'\') AS pdf_available',
 'sections'=>'id,publication_id,parent_id,section_no,title,content_html,tags,sort_order,status,version,updated_at',
 'calculator_rules'=>'id,rule_key,title,payload_json,version,is_active,updated_at'
];
if($module==='sections'){
 $sql='SELECT s.id,s.publication_id,s.parent_id,s.section_no,s.title,s.content_html,s.tags,s.sort_order,s.status,s.version,s.updated_at FROM sections s INNER JOIN publications p ON p.id=s.publication_id WHERE p.is_active=1 ORDER BY s.id ASC';
}else{
 $sql='SELECT '.$fields[$module].' FROM '.$module;
 if($module==='publications'||$module==='calculator_rules')$sql.=' WHERE is_active=1';
 $sql.=' ORDER BY id ASC';
}
$result=$conn->query($sql);$items=[];
while($row=$result->fetch_assoc()){
 if($module==='sections')$row['content_html']=html_to_plain_text($row['content_html']??'');
 if($module==='calculator_rules')$row['payload']=json_decode($row['payload_json'],true);
 if(isset($row['is_active']))$row['is_active']=(bool)$row['is_active'];
 if($module==='publications'){ $row['pdf_size']=(int)($row['pdf_size']??0); $row['pdf_version']=(int)($row['pdf_version']??0); }
 if(isset($row['pdf_available']))$row['pdf_available']=(bool)$row['pdf_available'];
 $items[]=$row;
}
out(['success'=>true,'module'=>$module,'version'=>$currentVersion,'since_version'=>$since,'records'=>$items,'count'=>count($items)]);