<?php
require_once __DIR__.'/common.php';
$modules=[];
foreach (['publications','sections','calculator_rules','income_tax_rules','tax_rates','surcharges','gp_rates','audit'] as $m) {
  $s=$conn->prepare('SELECT current_version, checksum_sha256, published_at FROM sync_versions WHERE module_name=?');
  $s->bind_param('s',$m); $s->execute(); $r=$s->get_result()->fetch_assoc();
  $defaultVersion=in_array($m,['tax_rates','surcharges','gp_rates','income_tax_rules','audit'],true)?0:1;
  $modules[$m]=['version'=>(int)($r['current_version']??$defaultVersion),'sha256'=>$r['checksum_sha256']??'','published_at'=>$r['published_at']??null];
}
$pub=max(array_map(fn($x)=>strtotime($x['published_at']??'1970-01-01'),$modules));
out(['success'=>true,'dataset_version'=>max(array_column($modules,'version')),'published_at'=>date('Y-m-d H:i:s',$pub),'min_app_version'=>'1.0.0','modules'=>$modules]);