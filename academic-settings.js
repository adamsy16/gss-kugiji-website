(function(){
 "use strict";
 async function load(db){
  if(!db)throw new Error("The school database is not ready.");
  const {data,error}=await db.from("academic_settings").select("academic_year,term,term_start_date,term_end_date,updated_at").eq("id",true).single();
  if(error)throw error;
  return data;
 }
 function applyDefaults(settings,root){
  root=root||document;
  const yearFields=["activeAcademicYear","resultYear","year","academicYear"];
  yearFields.forEach(id=>{const el=root.getElementById?root.getElementById(id):document.getElementById(id);if(el&&!el.readOnly)el.value=settings.academic_year||el.value;});
  const termFields=["activeAcademicTerm","term"];
  termFields.forEach(id=>{const el=root.getElementById?root.getElementById(id):document.getElementById(id);if(el&&[...el.options].some(o=>o.value===settings.term||o.text===settings.term))el.value=settings.term;});
 }
 window.GSSAcademicSettings={load,applyDefaults};
})();