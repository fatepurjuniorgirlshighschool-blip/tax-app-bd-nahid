import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../services/sync_service.dart';

enum ReferenceKind { taxRate, surcharge, gpRate, audit }

class ReferenceScreen extends StatefulWidget {
 final ReferenceKind kind;
 const ReferenceScreen({super.key,required this.kind});
 @override State<ReferenceScreen> createState()=>_ReferenceScreenState();
}
class _ReferenceScreenState extends State<ReferenceScreen>{
 List<Map<String,Object?>> records=[]; bool loading=true; bool _syncing=false;
 String get heading=>switch(widget.kind){ReferenceKind.taxRate=>'কর হার',ReferenceKind.surcharge=>'সারচার্জ',ReferenceKind.gpRate=>'জিপি রেট',ReferenceKind.audit=>'অডিট তালিকা'};
 String get module=>switch(widget.kind){ReferenceKind.taxRate=>'tax_rates',ReferenceKind.surcharge=>'surcharges',ReferenceKind.gpRate=>'gp_rates',ReferenceKind.audit=>'audit'};
 @override void initState(){super.initState();SyncService.instance.dataRevision.addListener(load);load();}
 @override void dispose(){SyncService.instance.dataRevision.removeListener(load);super.dispose();}
 Future<void> _syncNow()async{
  if(_syncing)return;
  setState(()=>_syncing=true);
  final ok=await SyncService.instance.syncAll();
  await load();
  if(!mounted)return;
  setState(()=>_syncing=false);
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(ok?'সর্বশেষ তথ্য Sync হয়েছে':'Sync হয়নি: ${SyncService.instance.lastError??'ইন্টারনেট পরীক্ষা করুন'}')));
 }
 Future<void> load()async{
  final db=await AppDatabase.instance.database; List<Map<String,Object?>> rows;
  if(widget.kind==ReferenceKind.gpRate){rows=await db.query('gp_rates',orderBy:'sort_order,business_type COLLATE NOCASE');}
  else{rows=await db.query('reference_records',where:'module_name=?',whereArgs:[module],orderBy:'year_label DESC,sort_order,record_id');}
  if(mounted)setState((){records=rows;loading=false;});
 }
 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:Text(heading),actions:[IconButton(onPressed:_syncing?null:_syncNow,tooltip:'Sync করুন',icon:_syncing?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.sync_rounded))]),
  body:loading?const Center(child:CircularProgressIndicator()):records.isEmpty?_EmptyReference(title:heading):
  widget.kind==ReferenceKind.gpRate?_GpRateList(records:records):
  ListView(padding:const EdgeInsets.fromLTRB(16,16,16,28),children:[
   Text('করবর্ষ অনুযায়ী তথ্য',style:TextStyle(color:Colors.blueGrey.shade600,fontWeight:FontWeight.w600)),
   const SizedBox(height:10),...records.map((r)=>_ExpandableReferenceCard(record:r,title:heading)),
   const Padding(padding:EdgeInsets.only(top:8),child:Text('bdincometax.com' ,style:TextStyle(fontSize:12,color:Colors.blueGrey))),
  ]));
}
class _ExpandableReferenceCard extends StatelessWidget{
 final Map<String,Object?> record;final String title;
 const _ExpandableReferenceCard({required this.record,required this.title});
 @override Widget build(BuildContext context){
  List<dynamic> tables=[];try{tables=jsonDecode('${record['tables_json']??'[]'}') as List<dynamic>;}catch(_){}
  final year='${record['year_label']??''}';
  final description='${record['description']??''}';
  return Card(margin:const EdgeInsets.only(bottom:12),child:ExpansionTile(
   shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
   collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
   tilePadding: const EdgeInsets.symmetric(horizontal:16,vertical:6),
   childrenPadding: const EdgeInsets.fromLTRB(12,0,12,14),
   leading: Container(width:38,height:38,decoration:BoxDecoration(color:const Color(0xFFE6F4F1),borderRadius:BorderRadius.circular(12)),child:const Icon(Icons.calendar_month_outlined,color:Color(0xFF0F766E),size:20)),
   title: Text('${record['title']??title}',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:15,color:Color(0xFF172554))),
   subtitle: Text([if(year.isNotEmpty)'করবর্ষ: $year','${tables.length}টি টেবিল'].join(' • '),style:TextStyle(color:Colors.blueGrey.shade600,fontSize:12)),
   children:[
    if(description.trim().isNotEmpty)Padding(padding:const EdgeInsets.only(bottom:6),child:Text(description,style:const TextStyle(height:1.4))),
    ...tables.map((t)=>_BorderedTableView(table:Map<String,dynamic>.from(t as Map))),
   ],
  ));
 }
}
class _BorderedTableView extends StatelessWidget{
 final Map<String,dynamic> table;
 const _BorderedTableView({required this.table});
 @override Widget build(BuildContext context){
  final cols=(table['columns'] as List? ?? []).map((e)=>'$e').toList();
  final rows=table['rows'] as List? ?? [];
  if(cols.isEmpty)return const SizedBox.shrink();
  return Padding(padding:const EdgeInsets.only(top:10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   if('${table['title']??''}'.isNotEmpty)Padding(padding:const EdgeInsets.only(bottom:8),child:Text('${table['title']}',style:const TextStyle(fontWeight:FontWeight.w700,fontSize:14,color:Color(0xFF172554)))),
   SingleChildScrollView(scrollDirection:Axis.horizontal,child:Table(
    border:TableBorder.all(color:const Color(0xFFD7DEE8),width:1),
    defaultVerticalAlignment:TableCellVerticalAlignment.middle,
    columnWidths:{for(var i=0;i<cols.length;i++)i:const FixedColumnWidth(150)},
    children:[
     TableRow(decoration:const BoxDecoration(color:Color(0xFFEFF4FA)),children:cols.map((c)=>Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),child:Text(c,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12.5,color:Color(0xFF172554))))).toList()),
     ...rows.map((raw){final row=raw is List?raw:[raw];return TableRow(children:List.generate(cols.length,(i)=>Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),child:Text(i<row.length?'${row[i]}':'',style:const TextStyle(fontSize:12.5,height:1.35)))));}),
    ],
   )),
  ]));
 }
}
class _GpRateList extends StatelessWidget{
 final List<Map<String,Object?>> records;const _GpRateList({required this.records});
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.fromLTRB(16,16,16,28),children:[
  const Text('ব্যবসা বা পণ্যের ধরন অনুযায়ী Standard Gross Profit Rate',style:TextStyle(color:Colors.blueGrey,fontSize:13)),
  const SizedBox(height:10),
  Card(margin:EdgeInsets.zero,child:Table(
   border:TableBorder.all(color:const Color(0xFFD7DEE8),width:1),
   columnWidths:const {0:FlexColumnWidth(3),1:FlexColumnWidth(2)},
   defaultVerticalAlignment:TableCellVerticalAlignment.middle,
   children:[
    const TableRow(decoration:BoxDecoration(color:Color(0xFFEFF4FA)),children:[
     Padding(padding:EdgeInsets.symmetric(horizontal:12,vertical:10),child:Text('ব্যবসা/পণ্যের ধরন',style:TextStyle(fontWeight:FontWeight.w800,fontSize:13,color:Color(0xFF172554)))),
     Padding(padding:EdgeInsets.symmetric(horizontal:12,vertical:10),child:Align(alignment:Alignment.centerRight,child:Text('GP Rate',style:TextStyle(fontWeight:FontWeight.w800,fontSize:13,color:Color(0xFF172554))))),
    ]),
    ...records.map((r)=>TableRow(children:[
     Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:9),child:Text('${r['business_type']??''}',style:const TextStyle(fontSize:13))),
     Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:9),child:Align(alignment:Alignment.centerRight,child:Text('${(r['rate'] as num?)?.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')??'0'}%',style:const TextStyle(fontWeight:FontWeight.w800,color:Color(0xFF0F766E),fontSize:14)))),
    ])),
   ],
  )),
  const Padding(padding:EdgeInsets.only(top:12),child:Text('এটি একটি সাধারণ GP Rate রেফারেন্স। প্রয়োগের আগে প্রযোজ্য তথ্য ও প্রেক্ষাপট যাচাই করুন।',style:TextStyle(color:Colors.blueGrey,fontSize:12))),
 ]);
}
class _EmptyReference extends StatelessWidget{
 final String title;const _EmptyReference({required this.title});
 @override Widget build(BuildContext context)=>Center(child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[
  Container(width:64,height:64,decoration:BoxDecoration(color:const Color(0xFFEAF0F8),borderRadius:BorderRadius.circular(20)),child:const Icon(Icons.inbox_outlined,size:30,color:Color(0xFF60758F))),
  const SizedBox(height:14),Text('$title-এর তথ্য পাওয়া যায়নি',style:const TextStyle(fontSize:16,fontWeight:FontWeight.w800)),
  const SizedBox(height:7),const Text('সার্ভারে তথ্য Publish করে অ্যাপ Sync করলে এখানে দেখা যাবে।',textAlign:TextAlign.center,style:TextStyle(color:Colors.blueGrey,height:1.4)),
 ])));
}
