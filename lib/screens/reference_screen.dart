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
 List<Map<String,Object?>> records=[]; bool loading=true;
 String get heading=>switch(widget.kind){ReferenceKind.taxRate=>'কর হার',ReferenceKind.surcharge=>'সারচার্জ',ReferenceKind.gpRate=>'জিপি রেট',ReferenceKind.audit=>'অডিট তালিকা'};
 String get module=>switch(widget.kind){ReferenceKind.taxRate=>'tax_rates',ReferenceKind.surcharge=>'surcharges',ReferenceKind.gpRate=>'gp_rates',ReferenceKind.audit=>'audit'};
 @override void initState(){super.initState();SyncService.instance.dataRevision.addListener(load);load();}
 @override void dispose(){SyncService.instance.dataRevision.removeListener(load);super.dispose();}
 Future<void> load()async{
  final db=await AppDatabase.instance.database; List<Map<String,Object?>> rows;
  if(widget.kind==ReferenceKind.gpRate){rows=await db.query('gp_rates',orderBy:'sort_order,business_type COLLATE NOCASE');}
  else if(widget.kind==ReferenceKind.audit){rows=[];}
  else{rows=await db.query('reference_records',where:'module_name=?',whereArgs:[module],orderBy:'year_label DESC,sort_order,record_id');}
  if(mounted)setState((){records=rows;loading=false;});
 }
 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:Text(heading),actions:[IconButton(onPressed:load,tooltip:'রিফ্রেশ',icon:const Icon(Icons.refresh_rounded))]),
  body:loading?const Center(child:CircularProgressIndicator()):records.isEmpty?_EmptyReference(title:heading):
  widget.kind==ReferenceKind.gpRate?_GpRateList(records:records):
  ListView(padding:const EdgeInsets.all(16),children:[
   Text('করবর্ষ অনুযায়ী তথ্য',style:TextStyle(color:Colors.blueGrey.shade600,fontWeight:FontWeight.w600)),
   const SizedBox(height:10),...records.map((r)=>_ReferenceCard(record:r,title:heading)),
   const Padding(padding:EdgeInsets.only(top:8),child:Text('প্রয়োগের আগে সংশ্লিষ্ট করবর্ষের মূল আইন ও প্রজ্ঞাপন যাচাই করুন।',style:TextStyle(fontSize:12,color:Colors.blueGrey))),
  ]));
}
class _ReferenceCard extends StatelessWidget{
 final Map<String,Object?> record;final String title;
 const _ReferenceCard({required this.record,required this.title});
 @override Widget build(BuildContext context){
  List<dynamic> tables=[];try{tables=jsonDecode('${record['tables_json']??'[]'}') as List<dynamic>;}catch(_){}
  return Card(margin:const EdgeInsets.only(bottom:12),child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Text('${record['title']??title}',style:const TextStyle(fontSize:16,fontWeight:FontWeight.w800,color:Color(0xFF172554))),
   if('${record['year_label']??''}'.isNotEmpty)Padding(padding:const EdgeInsets.only(top:4),child:Text('করবর্ষ: ${record['year_label']}',style:TextStyle(color:Colors.blueGrey.shade600,fontSize:12))),
   if('${record['description']??''}'.trim().isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Text('${record['description']}',style:const TextStyle(height:1.4))),
   const SizedBox(height:10),...tables.map((t)=>_DataTableView(table:Map<String,dynamic>.from(t as Map))),
  ])));
 }
}
class _DataTableView extends StatelessWidget{
 final Map<String,dynamic> table;const _DataTableView({required this.table});
 @override Widget build(BuildContext context){
  final cols=(table['columns'] as List? ?? []).map((e)=>'$e').toList();final rows=table['rows'] as List? ?? [];
  if(cols.isEmpty)return const SizedBox.shrink();
  return Padding(padding:const EdgeInsets.only(bottom:12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   if('${table['title']??''}'.isNotEmpty)Padding(padding:const EdgeInsets.only(bottom:7),child:Text('${table['title']}',style:const TextStyle(fontWeight:FontWeight.w700))),
   SingleChildScrollView(scrollDirection:Axis.horizontal,child:DataTable(columnSpacing:18,horizontalMargin:10,headingRowHeight:42,dataRowMinHeight:40,dataRowMaxHeight:64,
    columns:cols.map((c)=>DataColumn(label:Text(c,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12)))).toList(),
    rows:rows.map((raw){final row=raw as List;return DataRow(cells:List.generate(cols.length,(i)=>DataCell(ConstrainedBox(constraints:const BoxConstraints(maxWidth:180),child:Text(i<row.length?'${row[i]}':'',style:const TextStyle(fontSize:12))))));}).toList())),
  ]));
 }
}
class _GpRateList extends StatelessWidget{
 final List<Map<String,Object?>> records;const _GpRateList({required this.records});
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
  const Text('ব্যবসা বা পণ্যের ধরন অনুযায়ী Standard Gross Profit Rate',style:TextStyle(color:Colors.blueGrey,fontSize:13)),
  const SizedBox(height:12),Card(child:Column(children:[
   const Padding(padding:EdgeInsets.symmetric(horizontal:16,vertical:12),child:Row(children:[Expanded(child:Text('ব্যবসা/পণ্যের ধরন',style:TextStyle(fontWeight:FontWeight.w800))),Text('GP Rate',style:TextStyle(fontWeight:FontWeight.w800))])),
   const Divider(height:1),...records.map((r)=>Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:13),child:Row(children:[
    Expanded(child:Text('${r['business_type']??''}',style:const TextStyle(fontWeight:FontWeight.w600))),
    Text('${(r['rate'] as num?)?.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')??'0'}%',style:const TextStyle(fontWeight:FontWeight.w800,color:Color(0xFF0F766E),fontSize:15)),
   ]))),
  ])),const Padding(padding:EdgeInsets.only(top:12),child:Text('এটি একটি সাধারণ GP Rate রেফারেন্স। প্রয়োগের আগে প্রযোজ্য তথ্য ও প্রেক্ষাপট যাচাই করুন।',style:TextStyle(color:Colors.blueGrey,fontSize:12))),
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
