# encoding: UTF-8
# Read-only importer for trusted local RPGXP / Essentials data. No game scripts are evaluated.
require 'json'
require 'digest'
require 'base64'
require 'fileutils'
require 'optparse'
require 'set'

module RPG; end
module GameData; end
class LegacyRecord
  def self._load(bytes); obj=allocate; obj.instance_variable_set(:@__marshal_payload,bytes); obj; end
  def marshal_load(value); @__marshal_value=value; end
end
class Table < LegacyRecord
  def decode
    raw=@__marshal_payload
    raise 'short Table' unless raw && raw.bytesize>=20
    d,w,h,z,n=raw.unpack('V5')
    raise "invalid Table #{[d,w,h,z,n,raw.bytesize]}" unless (1..3).cover?(d) && n==w*h*z && raw.bytesize==20+2*n
    [w,h,z,raw.byteslice(20,2*n)]
  end
end
class Color < LegacyRecord; end
class Tone < LegacyRecord; end
class Rect < LegacyRecord; end
class PBAnimTiming < LegacyRecord; end
class PBAnimations < Array; end
class PBAnimation < Array; end
class OrderedHash < Hash
  # The native Intl_Messages class serializes parallel key/value arrays.
  def self._load(raw)
    keys,values=Marshal.load(raw)
    raise 'OrderedHash key/value mismatch' unless keys.is_a?(Array)&&values.is_a?(Array)&&keys.size==values.size
    new.tap{|h|keys.zip(values).each{|k,v|h[k]=v}}
  end
end

def load_legacy(path)
  bytes=File.binread(path)
  raise "native wrapped format (not plain Marshal): #{File.basename(path)}" if bytes.start_with?('CRACKERS-ASS-HOLE'.b)
  begin
    Marshal.load(bytes)
  rescue ArgumentError => e
    name=e.message[/undefined class\/module ([A-Za-z_][A-Za-z0-9_:]*)/,1]
    raise unless name && name.match?(/\A(?:RPG|GameData)::[A-Za-z0-9_:]+\z/)
    parent=Object
    name.split('::').each{|part| parent=parent.const_defined?(part,false) ? parent.const_get(part,false) : parent.const_set(part,Class.new(LegacyRecord))}
    retry
  end
end
def field(o,k); o.instance_variable_get("@#{k}"); end
def fields(o); o.instance_variables.to_h{|k| [k.to_s.delete_prefix('@'),o.instance_variable_get(k)]}; end
def string(s)
  t=s.dup
  t.force_encoding(Encoding::UTF_8) if t.encoding==Encoding::BINARY
  begin
    t=t.encode(Encoding::UTF_8)
    return t if t.valid_encoding? && !t.include?("\0")
  rescue EncodingError
  end
  {'$bytes'=>Base64.strict_encode64(s.b),'encoding'=>s.encoding.name}
end
def encode(v, active={})
  case v
  when NilClass,TrueClass,FalseClass,Integer then return v
  when Float then return v.finite? ? v : {'$float'=>v.to_s}
  when String then return string(v)
  when Symbol then return {'$symbol'=>v.to_s}
  end
  oid=v.object_id
  raise "cyclic object #{v.class}" if active[oid]
  active[oid]=true
  begin
    case v
    when Array
      values=v.map{|x|encode(x,active)}
      v.class==Array ? values : {'$class'=>v.class.name,'$array'=>values,'fields'=>fields(v).transform_values{|x|encode(x,active)}}
    when Hash
      row={'$hash'=>v.map{|k,x|[encode(k,active),encode(x,active)]},'$default'=>encode(v.default,active)}
      v.class==Hash ? row : row.merge('$class'=>v.class.name,'fields'=>fields(v).transform_values{|x|encode(x,active)})
    when Table
      w,h,z,raw=v.decode
      {'$class'=>'Table','size'=>[w,h,z],'values'=>raw.unpack('v*')}
    when Color,Tone,Rect
      raw=field(v,:__marshal_payload)
      {'$class'=>v.class.name,'raw_base64'=>Base64.strict_encode64(raw),'values'=>raw.bytesize==32 ? raw.unpack('E4') : (raw.bytesize==16 ? raw.unpack('l<4') : nil)}
    when LegacyRecord
      {'$class'=>v.class.name}.merge(fields(v).transform_values{|x|encode(x,active)})
    when Regexp then {'$regexp'=>v.source,'options'=>v.options}
    else raise "unsupported value #{v.class}"
    end
  ensure
    active.delete(oid)
  end
end
def write_json(path,data)
  FileUtils.mkdir_p(File.dirname(path)); tmp=path+'.tmp'
  File.binwrite(tmp,JSON.generate(data)); File.rename(tmp,path)
end
def hash_file(p); Digest::SHA256.file(p).hexdigest; end
def digest_record(p); {bytes:File.size(p),sha256:hash_file(p)}; end
def record(v); fields(v).transform_values{|x|encode(x)}; end

def export_databases(data,out,report)
  Dir.glob(File.join(data,'*')).sort.each do |p|
    name=File.basename(p);next unless name.end_with?('.dat','.rxdata');next if name.match?(/\AMap\d+\.rxdata\z/)||%w[MapInfos.rxdata Tilesets.rxdata Tilesets_backup.rxdata Scripts.rxdata PluginScripts.rxdata].include?(name)
    begin
      obj=load_legacy(p);payload=encode(obj);write_json(File.join(out,'database',name+'.json'),{source:digest_record(p),data:payload})
      report[:databases]<<{name:name,status:'decoded',entries:obj.respond_to?(:size) ? obj.size : nil,source:digest_record(p)}
    rescue StandardError => e
      report[:databases]<<{name:name,status:'unsupported',error:"#{e.class}: #{e.message}",source:digest_record(p)}
      FileUtils.mkdir_p(File.join(out,'opaque'));FileUtils.cp(p,File.join(out,'opaque',name))
    end
  end
end

opts={source:File.expand_path('../../mkxp-z',__dir__),out:File.expand_path('../imported',__dir__),assets:'manifest',maps:'all'}
OptionParser.new do |o|
  o.on('--source PATH'){|v|opts[:source]=File.expand_path(v)}
  o.on('--out PATH'){|v|opts[:out]=File.expand_path(v)}
  o.on('--maps IDS'){|v|opts[:maps]=v}
  o.on('--assets MODE'){|v|opts[:assets]=v}
  o.on('--databases-only'){opts[:db_only]=true}
end.parse!
src=opts[:source]; out=opts[:out]; data=File.join(src,'Data')
raise 'output inside source is forbidden' if out.downcase==src.downcase || out.downcase.start_with?(src.downcase+'/')
raise 'output exists; choose a fresh directory' if File.exist?(out)
raise 'assets must be manifest, referenced or all' unless %w[manifest referenced all].include?(opts[:assets])
FileUtils.mkdir_p(out)
report={schema:1,source:src,scope:opts[:db_only] ? 'databases-only' : opts[:maps],asset_mode:opts[:assets],maps:0,events:0,pages:0,commands:0,tiles:0,databases:[],errors:[],missing_assets:[],missing_transfers:[],code_counts:Hash.new(0)}
if opts[:db_only]
  export_databases(data,out,report)
  write_json(File.join(out,'report.json'),report)
  puts "databases decoded=#{report[:databases].count{|v|v[:status]=='decoded'}} unsupported=#{report[:databases].count{|v|v[:status]!='decoded'}}"
  exit 0
end
info_path=File.join(data,'MapInfos.rxdata'); infos=load_legacy(info_path)
tileset_path=File.join(data,'Tilesets.rxdata'); tilesets=load_legacy(tileset_path)
filemaps=Dir.glob(File.join(data,'Map*.rxdata')).filter_map{|p|m=File.basename(p).match(/\AMap(\d+)\.rxdata\z/); [m[1].to_i,p] if m}.to_h
ids=opts[:maps]=='all' ? infos.keys.sort : opts[:maps].split(',').map{|x|Integer(x)}.uniq
report[:indexed_maps]=infos.size; report[:unindexed_maps]=filemaps.keys-infos.keys; report[:missing_map_files]=infos.keys-filemaps.keys
write_json(File.join(out,'map_index.json'),infos.sort.map{|id,v|{id:id,info:record(v),exists:filemaps.key?(id)}})
report[:map_index_source]=digest_record(info_path)
report[:tileset_source]=digest_record(tileset_path)
used_tilesets=Set.new; references=Set.new
assets={}; asset_paths={}
%w[Graphics Audio Fonts Movies Hires].each do |dir|
  Dir.glob(File.join(src,dir,'**','*')).select{|p|File.file?(p)}.sort.each do |p|
    rel=p.delete_prefix(src+'/'); next unless rel.start_with?(dir+'/')
    key=rel.downcase
    raise "case-fold asset collision #{rel}" if assets.key?(key) && assets[key][:path]!=rel
    assets[key]={path:rel,bytes:File.size(p)}
    stem=rel.sub(/\.[^.\/]+\z/,'').downcase
    (asset_paths[stem] ||= []) << key
  end
end
def ref(set,folder,name);set.add([folder,name]) if name.is_a?(String)&&!name.empty?;end
def audio_ref(set,folder,a);ref(set,folder,field(a,:name)) if a;end
ids.each_with_index do |id,i|
  begin
    p=filemaps.fetch(id); map=load_legacy(p); w,h,z,raw=field(map,:data).decode
    raise 'map dimensions mismatch' unless [w,h]==[field(map,:width),field(map,:height)]
    tsid=field(map,:tileset_id); ts=tilesets[tsid];raise "missing tileset #{tsid}" unless ts
    used_tilesets.add(tsid)
    ref(references,'Graphics/Tilesets',field(ts,:tileset_name)); field(ts,:autotile_names).each{|n|ref(references,'Graphics/Autotiles',n)}
    %i[panorama fog battleback].each{|k|ref(references,"Graphics/#{ {panorama:'Panoramas',fog:'Fogs',battleback:'Battlebacks'}[k]}",field(ts,"#{k}_name"))}
    audio_ref(references,'Audio/BGM',field(map,:bgm)); audio_ref(references,'Audio/BGS',field(map,:bgs))
    events=field(map,:events); pages=0; commands=0; local_counts=Hash.new(0)
    event_rows=events.sort.map do |eid,e|
      raise "event key/id mismatch #{eid}" unless field(e,:id)==eid
      e_pages=field(e,:pages); pages+=e_pages.size
      e_pages.each do |pg|
        ref(references,'Graphics/Characters',field(field(pg,:graphic),:character_name))
        field(pg,:list).each do |c|
          code=field(c,:code); params=field(c,:parameters); local_counts[code]+=1; commands+=1
          if code==201 && params[0]==0 && !filemaps.key?(params[1]);report[:missing_transfers] << [id,eid,params[1]];end
          folder={241=>'Audio/BGM',245=>'Audio/BGS',249=>'Audio/ME',250=>'Audio/SE'}[code];audio_ref(references,folder,params[0]) if folder
          ref(references,'Graphics/Pictures',params[1]) if code==231
        end
      end
      {id:eid,fields:record(e)}
    end
    meta=fields(map).reject{|k,_|%w[data events].include?(k)}.transform_values{|v|encode(v)}
    tile_name="#{id}.tiles"; mp=File.join(out,'maps',"#{id}.json"); FileUtils.mkdir_p(File.dirname(mp))
    File.binwrite(File.join(out,'maps',tile_name),raw)
    write_json(mp,{id:id,name:field(infos[id],:name),width:w,height:h,layers:z,tileset_id:tsid,tiles_file:tile_name,tiles_sha256:Digest::SHA256.hexdigest(raw),source:digest_record(p),metadata:meta,events:event_rows})
    report[:maps]+=1;report[:tiles]+=w*h*z;report[:events]+=events.size;report[:pages]+=pages;report[:commands]+=commands;local_counts.each{|k,v|report[:code_counts][k]+=v}
  rescue StandardError => e
    report[:errors] << {map:id,error:"#{e.class}: #{e.message}",source:filemaps.key?(id) ? digest_record(filemaps[id]) : nil}
  end
  puts "maps #{i+1}/#{ids.size} ok=#{report[:maps]} errors=#{report[:errors].size}" if (i+1)%1000==0
end
used_tilesets.sort.each{|id|write_json(File.join(out,'tilesets',"#{id}.json"),{id:id,fields:record(tilesets[id])})}
report[:tilesets]=used_tilesets.size
# Export all compiled database files except executable script archives. Preserve class and hash-key types.
export_databases(data,out,report)
resolved=Set.new
references.each do |folder,name|
  key=(folder+'/'+name).downcase; matches=assets.key?(key) ? [key] : asset_paths[key]||[]
  if matches.empty?;report[:missing_assets]<<[folder,name];else;matches.each{|k|resolved.add(k)};end
end
selected=opts[:assets]=='all' ? assets.keys : opts[:assets]=='referenced' ? resolved.to_a : []
selected.each do |k|
  row=assets.fetch(k);rel=row[:path];from=File.join(src,rel);to=File.join(out,'assets',rel)
  FileUtils.mkdir_p(File.dirname(to));FileUtils.cp(from,to);row[:sha256]=hash_file(from);raise "asset copy mismatch #{rel}" unless hash_file(to)==row[:sha256]
end
write_json(File.join(out,'assets_manifest.json'),assets.values.map{|v|v.merge(referenced:resolved.include?(v[:path].downcase),copied:selected.include?(v[:path].downcase))})
report[:asset_inventory]=assets.size;report[:asset_referenced]=resolved.size;report[:asset_copied]=selected.size
report[:excluded_scripts]=%w[Scripts.rxdata PluginScripts.rxdata].map{|n|{name:n,source:digest_record(File.join(data,n))}}
write_json(File.join(out,'report.json'),report)
puts JSON.generate(report.reject{|k,_|%i[code_counts missing_assets missing_transfers errors unindexed_maps missing_map_files databases].include?(k)})
puts "errors=#{report[:errors].size} unsupported_db=#{report[:databases].count{|v|v[:status]!='decoded'}} missing_assets=#{report[:missing_assets].size} missing_transfers=#{report[:missing_transfers].size}"
exit(report[:errors].empty? ? 0 : 2)
