/* Odot's Yjs bridge: project, fold and merge OpenTodo "ydoc:v1:" notes. */
(function () {
  'use strict';
  var BODY = 'b:';
  var DEFAULT_BODY = 'b:000000000000000:';
  var PREFIX = 'ydoc:v1:';
  var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

  function b64ToBytes(text) {
    var clean = String(text || '').replace(/[^A-Za-z0-9+/=]/g, '');
    var out = [];
    var i = 0;
    while (i < clean.length) {
      var a = B64.indexOf(clean.charAt(i++));
      var b = B64.indexOf(clean.charAt(i++));
      var c = clean.charAt(i++) === '=' ? -1 : B64.indexOf(clean.charAt(i - 1));
      var d = clean.charAt(i++) === '=' ? -1 : B64.indexOf(clean.charAt(i - 1));
      out.push(((a << 2) | (b >> 4)) & 255);
      if (c >= 0) out.push(((b << 4) | (c >> 2)) & 255);
      if (d >= 0) out.push(((c << 6) | d) & 255);
    }
    return new Uint8Array(out);
  }

  function bytesToB64(bytes) {
    var out = '';
    for (var i = 0; i < bytes.length; i += 3) {
      var a = bytes[i];
      var b = i + 1 < bytes.length ? bytes[i + 1] : 0;
      var c = i + 2 < bytes.length ? bytes[i + 2] : 0;
      out += B64.charAt(a >> 2);
      out += B64.charAt(((a & 3) << 4) | (b >> 4));
      out += i + 1 < bytes.length ? B64.charAt(((b & 15) << 2) | (c >> 6)) : '=';
      out += i + 2 < bytes.length ? B64.charAt(c & 63) : '=';
    }
    return out;
  }

  function newDoc(clientID) {
    var doc = new Y.Doc();
    if (clientID) doc.clientID = clientID;
    return doc;
  }

  function docBytes(value) {
    if (typeof value !== 'string' || value.indexOf(PREFIX) !== 0) return null;
    try { return b64ToBytes(value.slice(PREFIX.length)); } catch (e) { return null; }
  }

  function decode(value) {
    var doc = newDoc();
    if (value === '' || value === null || value === undefined) return doc;
    var bytes = docBytes(value);
    if (!bytes) return null;
    try {
      Y.applyUpdate(doc, bytes);
      activeBody(doc);
      return doc;
    } catch (e) {
      return null;
    }
  }

  function encode(doc) {
    return PREFIX + bytesToB64(Y.encodeStateAsUpdate(doc));
  }

  function activeName(doc) {
    var best = DEFAULT_BODY;
    doc.share.forEach(function (_value, name) {
      if (name.indexOf(BODY) === 0 && name > best) best = name;
    });
    return best;
  }

  function activeBody(doc) {
    return doc.getXmlFragment(activeName(doc));
  }

  function foldClient(name) {
    var h = 0x811c9dc5;
    for (var i = 0; i < name.length; i++) {
      h ^= name.charCodeAt(i);
      h = Math.imul(h, 0x01000193) >>> 0;
    }
    return h || 1;
  }

  function bodyName(ts, device) {
    var n = String(Math.max(0, Math.floor(ts || 0)));
    while (n.length < 15) n = '0' + n;
    return BODY + n + ':' + String(device || '');
  }

  function markdownOfText(text) {
    var delta = [];
    try { delta = text.toDelta(); } catch (e) { return String(text); }
    var out = '';
    for (var i = 0; i < delta.length; i++) {
      var op = delta[i];
      var piece = String(op.insert || '');
      var attrs = op.attributes || {};
      if (attrs.code) piece = '`' + piece + '`';
      if (attrs.em) piece = '*' + piece + '*';
      if (attrs.strong) piece = '**' + piece + '**';
      if (attrs.strike) piece = '~~' + piece + '~~';
      if (attrs.link && attrs.link.href) piece = '[' + piece + '](' + attrs.link.href + ')';
      out += piece;
    }
    return out;
  }

  function textOf(node) {
    if (node instanceof Y.XmlText) return markdownOfText(node);
    if (node instanceof Y.XmlElement) {
      var s = '';
      for (var i = 0; i < node.length; i++) s += textOf(node.get(i));
      return s;
    }
    return '';
  }

  // OpenTodo stores an embed as a full paragraph's link mark. An empty
  // embed string means the whole note, while an absent key is a normal link.
  function renderEmbed(node) {
    var href = '';
    var label = '';
    for (var i = 0; i < node.length; i++) {
      var child = node.get(i);
      if (!(child instanceof Y.XmlText)) return null;
      var runs = child.toDelta();
      for (var j = 0; j < runs.length; j++) {
        var run = runs[j];
        var link = run.attributes && run.attributes.link;
        if (!link || typeof run.insert !== 'string') return null;
        if (!href) {
          if (typeof link.embed !== 'string' || !/^\?note=[\w-]+$/.test(link.href)) return null;
          href = link.href;
        }
        if (link.href !== href) return null;
        label += run.insert;
      }
    }
    return href ? '![' + label.replace(/\n/g, ' ').replace(/[\\[\]]/g, '\\$&') + '](' + href + ')' : null;
  }

  function renderBlock(node, indent) {
    if (node instanceof Y.XmlText) return markdownOfText(node);
    if (!(node instanceof Y.XmlElement)) return '';
    var name = node.nodeName;
    var text = '';
    for (var i = 0; i < node.length; i++) text += renderInlineNode(node.get(i), indent);
    switch (name) {
      case 'heading':
        var level = Number(node.getAttribute('level') || 1);
        return new Array(level + 1).join('#') + ' ' + text;
      case 'paragraph':
        return text.indexOf('](?note=') >= 0 ? renderEmbed(node) || text : text;
      case 'bullet_list':
      case 'ordered_list':
        var lines = [];
        var number = 1;
        for (var j = 0; j < node.length; j++) {
          var child = node.get(j);
          if (child instanceof Y.XmlElement && child.nodeName === 'list_item') {
            lines.push(renderListItem(child, indent, name === 'ordered_list', number++));
          } else if (child instanceof Y.XmlElement) {
            lines.push(indent + renderBlock(child, indent));
          }
        }
        return lines.filter(function (line) { return line.length > 0; }).join('\n');
      case 'blockquote':
        var quote = '';
        for (var k = 0; k < node.length; k++) {
          var part = renderBlock(node.get(k), '');
          if (part) quote += (quote ? '\n' : '') + part;
        }
        return quote.split('\n').map(function (line) { return '> ' + line; }).join('\n');
      case 'code_block':
        var lang = node.getAttribute('lang') || '';
        return '```' + lang + '\n' + text + '\n```';
      case 'table':
        return text;
      case 'table_row':
        return '| ' + text + ' |';
      case 'table_cell':
      case 'table_header':
        return text;
      default:
        return text;
    }
  }

  function renderInlineNode(node, indent) {
    if (node instanceof Y.XmlText) return markdownOfText(node);
    if (node instanceof Y.XmlElement) return renderBlock(node, indent);
    return '';
  }

  function renderListItem(node, indent, ordered, number) {
    var checked = node.getAttribute('checked');
    var marker = checked === true || checked === 'true'
      ? '- [x] '
      : checked === false || checked === 'false'
        ? '- [ ] '
        : ordered
          ? Number(number || 1) + '. '
          : '- ';
    var body = '';
    for (var i = 0; i < node.length; i++) {
      var child = node.get(i);
      if (child instanceof Y.XmlElement && (child.nodeName === 'bullet_list' || child.nodeName === 'ordered_list')) {
        body += '\n' + renderBlock(child, indent + '  ');
      } else {
        body += renderInlineNode(child, indent);
      }
    }
    return indent + marker + body.trim();
  }

  function project(value) {
    var doc = decode(value);
    if (!doc) return '';
    var body = activeBody(doc);
    var blocks = [];
    for (var i = 0; i < body.length; i++) {
      var block = renderBlock(body.get(i), '');
      if (block.trim().length > 0) blocks.push(block);
    }
    return blocks.join('\n\n').replace(/\s+$/, '');
  }

  function addText(parent, text, attrs) {
    var t = new Y.XmlText();
    parent.insert(parent.length, [t]);
    if (text) t.insert(0, text, attrs || {});
    return t;
  }

  function parseInline(text) {
    var runs = [];
    var pattern = /(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`|~~[^~]+~~|\[[^\]]+\]\([^)]+\))/g;
    var last = 0;
    var match;
    while ((match = pattern.exec(text))) {
      if (match.index > last) runs.push({ text: text.slice(last, match.index), attrs: {} });
      var token = match[0];
      if (token.indexOf('**') === 0) runs.push({ text: token.slice(2, -2), attrs: { strong: {} } });
      else if (token.indexOf('~~') === 0) runs.push({ text: token.slice(2, -2), attrs: { strike: {} } });
      else if (token.indexOf('`') === 0) runs.push({ text: token.slice(1, -1), attrs: { code: {} } });
      else if (token.indexOf('[') === 0) {
        var cut = token.indexOf('](');
        runs.push({ text: token.slice(1, cut), attrs: { link: { href: token.slice(cut + 2, -1) } } });
      } else runs.push({ text: token.slice(1, -1), attrs: { em: {} } });
      last = pattern.lastIndex;
    }
    if (last < text.length) runs.push({ text: text.slice(last), attrs: {} });
    return runs.length ? runs : [{ text: text, attrs: {} }];
  }

  function paragraph(text) {
    var p = new Y.XmlElement('paragraph');
    var runs = parseInline(text);
    for (var i = 0; i < runs.length; i++) {
      var attrs = {};
      for (var key in runs[i].attrs) attrs[key] = runs[i].attrs[key];
      addText(p, runs[i].text, attrs);
    }
    return p;
  }

  var EMBED_LINE = /^ {0,3}!\[((?:\\.|[^\]\\])+)\]\((\?note=[\w-]+)\)[ \t]*$/;

  function parseBlocks(markdown) {
    var lines = String(markdown || '').replace(/\r\n/g, '\n').split('\n');
    var blocks = [];
    var i = 0;
    while (i < lines.length) {
      var line = lines[i];
      if (/^\s*$/.test(line)) { i++; continue; }
      var embed = EMBED_LINE.exec(line);
      if (embed) {
        var label = embed[1].replace(/\\(.)/g, '$1');
        var section = /#([^#\s][^#]*)$/.exec(label);
        var reference = new Y.XmlElement('paragraph');
        addText(reference, label, { link: { href: embed[2], embed: section ? section[1].trim() : '' } });
        blocks.push(reference);
        i++;
        continue;
      }
      if (/^```/.test(line)) {
        var lang = line.slice(3).trim();
        var code = [];
        i++;
        while (i < lines.length && !/^```/.test(lines[i])) code.push(lines[i++]);
        if (i < lines.length) i++;
        var codeEl = new Y.XmlElement('code_block');
        if (lang) codeEl.setAttribute('lang', lang);
        addText(codeEl, code.join('\n'));
        blocks.push(codeEl);
        continue;
      }
      var heading = /^(#{1,6})\s+(.*)$/.exec(line);
      if (heading) {
        var h = new Y.XmlElement('heading');
        h.setAttribute('level', String(heading[1].length));
        addText(h, heading[2]);
        blocks.push(h);
        i++;
        continue;
      }
      if (/^>\s?/.test(line)) {
        var quoteLines = [];
        while (i < lines.length && /^>\s?/.test(lines[i])) {
          quoteLines.push(lines[i].replace(/^>\s?/, ''));
          i++;
        }
        var quote = new Y.XmlElement('blockquote');
        quote.insert(0, [paragraph(quoteLines.join('\n'))]);
        blocks.push(quote);
        continue;
      }
      var item = /^(\s*)([-*+]|\d+[.)])\s+(.*)$/.exec(line);
      if (item) {
        var ordered = /\d/.test(item[2]);
        var list = new Y.XmlElement(ordered ? 'ordered_list' : 'bullet_list');
        while (i < lines.length) {
          var row = /^(\s*)([-*+]|\d+[.)])\s+(.*)$/.exec(lines[i]);
          if (!row || /\d/.test(row[2]) !== ordered) break;
          var itemEl = new Y.XmlElement('list_item');
          var body = row[3];
          var box = /^\[([ xX])\]\s+(.*)$/.exec(body);
          if (box) {
            itemEl.setAttribute('checked', box[1].toLowerCase() === 'x');
            body = box[2];
          }
          itemEl.insert(0, [paragraph(body)]);
          list.insert(list.length, [itemEl]);
          i++;
        }
        blocks.push(list);
        continue;
      }
      var para = [];
      while (i < lines.length && !/^\s*$/.test(lines[i]) && !EMBED_LINE.test(lines[i]) && !/^(#{1,6})\s|^```|^>\s?|^(\s*)([-*+]|\d+[.)])\s+/.test(lines[i])) {
        para.push(lines[i++]);
      }
      blocks.push(paragraph(para.join('\n')));
    }
    return blocks;
  }

  function fold(value, description, ts, device) {
    var doc = decode(value);
    if (!doc) doc = newDoc();
    var name = bodyName(ts, device);
    var client = foldClient(name);
    if (Y.getState(doc.store, client) === 0) {
      var tmp = newDoc(client);
      var fragment = tmp.getXmlFragment(name);
      fragment.insert(0, parseBlocks(description));
      Y.applyUpdate(doc, Y.encodeStateAsUpdate(tmp));
    }
    doc.transact(function () {
      doc.share.forEach(function (_value, key) {
        if (key.indexOf(BODY) !== 0 || key >= name) return;
        var old = doc.getXmlFragment(key);
        if (old.length > 0) old.delete(0, old.length);
      });
    });
    return encode(doc);
  }

  function foldAppend(value, id, text) {
    var doc = decode(value);
    if (!doc) return null;
    var body = activeBody(doc);
    var blocks = body.toArray();
    for (var i = 0; i < blocks.length; i++) {
      var block = blocks[i];
      if (block instanceof Y.XmlElement && block.getAttribute('append') === id) return value;
    }
    var nodes = parseBlocks(text);
    if (nodes.length === 0) return value;
    var at = body.length;
    body.insert(at, nodes);
    for (var j = 0; j < nodes.length; j++) {
      var inserted = body.get(at + j);
      if (inserted instanceof Y.XmlElement) inserted.setAttribute('append', id);
    }
    return encode(doc);
  }

  function dedupeAppends(value) {
    var doc = decode(value);
    if (!doc) return null;
    var body = activeBody(doc);
    var copies = {};
    var blocks = body.toArray();
    for (var i = 0; i < blocks.length; i++) {
      var block = blocks[i];
      if (!(block instanceof Y.XmlElement)) continue;
      var id = block.getAttribute('append');
      if (typeof id !== 'string' || !id) continue;
      var item = block._item;
      var client = item && item.id ? item.id.client : Number.MAX_SAFE_INTEGER;
      if (!copies[id]) copies[id] = {};
      if (!copies[id][client]) copies[id][client] = true;
    }
    var keep = {};
    var any = false;
    for (var key in copies) {
      var clients = Object.keys(copies[key]).map(Number);
      if (clients.length < 2) continue;
      clients.sort(function (a, b) { return a - b; });
      keep[key] = clients[0];
      any = true;
    }
    if (!any) return null;
    doc.transact(function () {
      for (var n = body.length - 1; n >= 0; n--) {
        var block = body.get(n);
        if (!(block instanceof Y.XmlElement)) continue;
        var id = block.getAttribute('append');
        if (typeof id !== 'string' || !keep.hasOwnProperty(id)) continue;
        var item = block._item;
        var client = item && item.id ? item.id.client : Number.MAX_SAFE_INTEGER;
        if (client !== keep[id]) body.delete(n, 1);
      }
    });
    return encode(doc);
  }

  function merge(a, b) {
    if (!a) return b || '';
    if (!b) return a;
    var da = decode(a);
    var bytes = docBytes(b);
    if (!da || !bytes) return a;
    try { Y.applyUpdate(da, bytes); } catch (e) { return a; }
    return encode(da);
  }

  function sameBytes(a, b) {
    if (!a || !b || a.length !== b.length) return false;
    for (var i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
    return true;
  }

  function mergeInfo(a, b) {
    if (!b) return JSON.stringify({ doc: a || '', changed: false });
    if (!a) return JSON.stringify({ doc: b, changed: true });
    var da = decode(a);
    var bytes = docBytes(b);
    if (!da || !bytes) return JSON.stringify({ doc: a, changed: false });
    var before = Y.encodeStateVector(da);
    try { Y.applyUpdate(da, bytes); } catch (e) {
      return JSON.stringify({ doc: a, changed: false });
    }
    var after = Y.encodeStateVector(da);
    return JSON.stringify({ doc: encode(da), changed: !sameBytes(before, after) });
  }

  function projectResult(value) {
    var doc = decode(value);
    if (!doc) return JSON.stringify({ ok: false });
    return JSON.stringify({ ok: true, text: project(value) });
  }

  function checkedInfo(value) {
    var doc = decode(value);
    if (!doc) return JSON.stringify({ ok: false });
    var body = activeBody(doc);
    for (var i = 0; i < body.length; i++) {
      var block = body.get(i);
      if (!(block instanceof Y.XmlElement)) continue;
      for (var j = 0; j < block.length; j++) {
        var item = block.get(j);
        if (item instanceof Y.XmlElement && item.nodeName === 'list_item') {
          var v = item.getAttribute('checked');
          return JSON.stringify({ ok: true, type: typeof v, value: v });
        }
      }
    }
    return JSON.stringify({ ok: false });
  }

  globalThis.OdotNotes = {
    project: project,
    projectResult: projectResult,
    fold: fold,
    foldAppend: foldAppend,
    dedupeAppends: dedupeAppends,
    merge: merge,
    mergeInfo: mergeInfo,
    checkedInfo: checkedInfo,
    version: '1'
  };
})();
