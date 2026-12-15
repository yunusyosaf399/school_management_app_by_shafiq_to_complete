import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../database/app_database.dart';
import '../../services/auto_sync_service.dart';
import '../../services/demo_data_service.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final app = AppDatabase.instance;
  Map<String,Object?>? school;
  List<Map<String,Object?>> years = [];
  bool busy = true;
  String? error;

  @override
  void initState() {super.initState();load();}

  Future<void> load() async {
    if (!mounted) return;
    setState((){busy=true;error=null;});
    try {
      final s = await app.getSchoolForSync();
      if (s==null) throw StateError('School not configured.');
      final db=await app.database;
      final y=await db.query('academic_years',where:'school_id=?',whereArgs:[s['id']],orderBy:'academic_year DESC');
      if(mounted)setState((){school=s;years=y;});
    } catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }

  void message(String text) {
    if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));
  }

  Future<void> run(Future<void> Function() task) async {
    if(busy)return;
    setState(()=>busy=true);
    try {await task();await load();}
    catch(e){message(e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> editSchool() async {
    final s=school!;
    final values=[for(final k in ['school_name','address','phone','email']) s[k]?.toString()??''];
    final result=await showDialog<List<String>>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('School details'),
      content:SizedBox(width:480,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        for(var i=0;i<values.length;i++) Padding(padding:const EdgeInsets.only(bottom:12),child:TextFormField(initialValue:values[i],
          decoration:InputDecoration(labelText:['School name','Address','Phone','School email'][i]),onChanged:(v)=>values[i]=v)),
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,values),child:const Text('Save'))],
    ));
    if(result==null||!mounted)return;
    if(result.first.trim().isEmpty){message('School name is required.');return;}
    await run(()async{
      final client=Supabase.instance.client;
      final user=client.auth.currentUser;
      if(user==null)throw StateError('Please sign in again.');
      final changes=<String,dynamic>{'school_name':result[0].trim(),'address':result[1].trim(),'phone':result[2].trim(),'email':result[3].trim()};
      await client.from('schools').update(changes).eq('id',s['sync_id'].toString()).eq('owner_user_id',user.id).select('id').single();
      final db=await app.database;
      await db.update('schools',{...changes,'updated_at':DateTime.now().toIso8601String()},where:'id=?',whereArgs:[s['id']]);
      message('School details saved.');
    });
  }

  Future<void> selectYear(int? id,{String? newYear}) async {
    await run(()async{
      final db=await app.database;
      await db.transaction((tx)async{
        var selected=id;
        if(newYear!=null){
          final existing=await tx.query('academic_years',where:'school_id=? AND academic_year=?',whereArgs:[school!['id'],newYear]);
          selected=existing.isNotEmpty?existing.first['id'] as int:await tx.insert('academic_years',{
            'school_id':school!['id'],'academic_year':newYear,'is_active':0,'created_at':DateTime.now().toIso8601String()});
        }
        final match=await tx.query('academic_years',where:'school_id=? AND id=?',whereArgs:[school!['id'],selected]);
        if(match.isEmpty)throw StateError('Academic year not found.');
        await tx.update('academic_years',{'is_active':0},where:'school_id=?',whereArgs:[school!['id']]);
        await tx.update('academic_years',{'is_active':1},where:'school_id=? AND id=?',whereArgs:[school!['id'],selected]);
      });
      message('Active academic year updated.');
    });
  }

  Future<void> addYear() async {
    String value='';
    final year=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Add academic year'),
      content:TextField(decoration:const InputDecoration(labelText:'Academic year',hintText:'2026-2027'),onChanged:(v)=>value=v.trim()),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,value),child:const Text('Add'))]));
    if(year==null||!mounted)return;
    if(!RegExp(r'^\d{4}-\d{4}$').hasMatch(year)||int.parse(year.substring(5))!=int.parse(year.substring(0,4))+1){message('Use consecutive years, e.g. 2026-2027.');return;}
    await selectYear(null,newYear:year);
  }

  Future<void> demo() async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Install six months of sample data?'),
      content:const Text('Only an empty test/demo school is eligible. This adds fictional students, teachers, classes, subjects, tuition, transport and attendance on this device. Do not use these records for real payments.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Install demo data'))]));
    if(ok!=true||!mounted)return;
    await run(()async{
      await DemoDataService.seed();
      message('Six months of synthetic sample data installed.');
    });
  }

  Future<void> signOut() async {
    try{await Supabase.instance.client.auth.signOut();}
    catch(e){message('Sign out failed: $e');}
  }

  @override
  Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Settings',style:TextStyle(fontSize:25,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    if(busy)const LinearProgressIndicator(),
    if(error!=null)Text(error!),
    if(school!=null)...[
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(school!['school_name'].toString(),style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        if((school!['address']??'').toString().isNotEmpty)Text(school!['address'].toString()),
        if((school!['phone']??'').toString().isNotEmpty)Text(school!['phone'].toString()),
        if((school!['email']??'').toString().isNotEmpty)Text(school!['email'].toString()),
        const SizedBox(height:8),
        OutlinedButton.icon(onPressed:busy?null:editSchool,icon:const Icon(Icons.edit),label:const Text('Edit school details')),
      ]))),
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Academic years',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        for(final y in years) ListTile(contentPadding:EdgeInsets.zero,title:Text(y['academic_year'].toString()),subtitle:Text(y['is_active']==1?'Active':'Inactive'),
          trailing:y['is_active']==1?const Icon(Icons.check_circle):TextButton(onPressed:busy?null:()=>selectYear(y['id'] as int),child:const Text('Activate'))),
        OutlinedButton.icon(onPressed:busy?null:addYear,icon:const Icon(Icons.add),label:const Text('Add academic year')),
      ]))),
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Demo data',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        const Text('For a separate empty test school only. Name it Test School or Demo School first. The sample ledger is local; it is not automatically uploaded to Supabase.'),
        const SizedBox(height:8),
        FilledButton.tonalIcon(onPressed:busy||!DemoDataService.isDemoSchool(school!['school_name'].toString())?null:demo,icon:const Icon(Icons.science_outlined),label:const Text('Install six-month demo')),
      ]))),
    ],
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Cloud account',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
      Text(Supabase.instance.client.auth.currentUser?.email??'Signed out'),
      const SizedBox(height:8),
      ValueListenableBuilder<CloudSyncState>(valueListenable:AutoSyncService.instance.status,builder:(context,state,_)=>Text('Sync status: ${state.name}')),
      Wrap(spacing:8,children:[
        OutlinedButton.icon(onPressed:busy?null:()=>run(()async{await AutoSyncService.instance.syncNow();}),icon:const Icon(Icons.sync),label:const Text('Sync now')),
        TextButton.icon(onPressed:busy?null:signOut,icon:const Icon(Icons.logout),label:const Text('Sign out')),
      ]),
      const Text('Tuition, transport and exam records are device-local. Preserve the local database before uninstalling.'),
    ]))),
  ]);
}
