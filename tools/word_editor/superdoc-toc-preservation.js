import {readFileSync} from 'node:fs';

// v1 TOC omits instructionTokens supported by adjacent field translators.
// Keep imported tokens only while the instruction attribute is unchanged.
export function preserveTocInstructions() {
  let converterPatched=false, schemaPatched=false;
  const once=(code,needle,replacement)=>{
    if(code.split(needle).length!==2) throw new Error('Review SuperDoc TOC preservation patch: source changed.');
    return code.replace(needle,replacement);
  };
  return {
    name:'superdoc-1.47.2-toc-preservation', enforce:'pre',
    buildStart() {
      converterPatched=schemaPatched=false;
      const pkg=JSON.parse(readFileSync(new URL('./node_modules/superdoc/package.json',import.meta.url),'utf8'));
      if(pkg.version!=='1.47.2') throw new Error('Review TOC patch before changing SuperDoc.');
    },
    transform(code,id) {
      const path=id.replaceAll('\\','/');
      if(!path.includes('/superdoc/dist/chunks/') || !id.endsWith('.es.js')) return null;
      if(path.includes('/SuperConverter-')) {
        const start=code.indexOf('function preProcessTocInstruction(');
        const end=code.indexOf('\nfunction normalizeFieldContentToParagraphs',start);
        if(start<0 || end<0)throw new Error('Missing TOC preprocessor.');
        let pre=code.slice(start,end);
        pre=once(pre,'attributes: { instruction: instrText },',
          'attributes: { instruction: instrText, instructionTokens: options.instructionTokens ?? null },');
        code=code.slice(0,start)+pre+code.slice(end);
        const toc=code.indexOf('var XML_NODE_NAME$11 = "sd:tableOfContents";');
        const tocEnd=code.indexOf('\nvar XML_NODE_NAME$10',toc);
        if(toc<0 || tocEnd<0)throw new Error('Missing TOC translator.');
        let translator=code.slice(toc,tocEnd);
        translator=once(translator,'instruction: node.attributes?.instruction || "",',
          'instruction: node.attributes?.instruction || "",\n\t\t\tinstructionTokens: node.attributes?.instructionTokens ?? null,\n\t\t\tdocxSourceInstruction: node.attributes?.instruction || "",');
        const decode=translator.indexOf('var decode$15 = (params) => {');
        const config=translator.indexOf('\nconst config$12',decode);
        if(decode<0 || config<0)throw new Error('Missing TOC exporter.');
        translator=translator.slice(0,decode)+`var decode$15 = (params) => {
\tconst { node } = params;
\tconst contentNodes = (Array.isArray(node.content) ? node.content : []).map(n => exportSchemaToJson({...params,node:n}));
\tconst tokens = node.attrs?.instruction === node.attrs?.docxSourceInstruction ? node.attrs?.instructionTokens : null;
\treturn wrapParagraphsAsComplexField(contentNodes, buildInstructionElements(node.attrs?.instruction, tokens));
};`+translator.slice(config);
        code=code.slice(0,toc)+translator+code.slice(tocEnd);
        converterPatched=true;
        return {code,map:null};
      }
      if(path.includes('/src-') && code.includes('const TableOfContents = Node$1.create({')) {
        const start=code.indexOf('const TableOfContents = Node$1.create({');
        const end=code.indexOf('\nconst TocPageNumber',start);
        if(end<0)throw new Error('Missing TOC schema boundary.');
        let schema=code.slice(start,end);
        schema=once(schema,'\t\t\tinstruction: {\n',
          '\t\t\tinstructionTokens: { default: null, rendered: false },\n\t\t\tdocxSourceInstruction: { default: null, rendered: false },\n\t\t\tinstruction: {\n');
        schemaPatched=true;
        return {code:code.slice(0,start)+schema+code.slice(end),map:null};
      }
      return null;
    },
    buildEnd(error) {
      if(!error && (!converterPatched || !schemaPatched))throw new Error('TOC preservation patch was not fully applied.');
    },
  };
}
