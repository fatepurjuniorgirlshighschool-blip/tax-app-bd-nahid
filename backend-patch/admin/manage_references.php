<?php
require_once __DIR__.'/_init.php';
require_admin();

$type = $_GET['type'] ?? 'tax_rate';
if (!in_array($type, ['tax_rate', 'surcharge', 'audit'], true)) exit('Invalid module');
$id = (int)($_GET['id'] ?? 0);
$record = null;
$tableData = [];

if ($id) {
    $s = $conn->prepare('SELECT * FROM reference_sets WHERE id=? AND module_type=?');
    $s->bind_param('is', $id, $type);
    $s->execute();
    $record = $s->get_result()->fetch_assoc();
    if (!$record) exit('Record not found');

    $s = $conn->prepare('SELECT table_title,columns_json,rows_json,sort_order FROM reference_tables WHERE reference_set_id=? ORDER BY sort_order,id');
    $s->bind_param('i', $id);
    $s->execute();
    $res = $s->get_result();
    while ($r = $res->fetch_assoc()) {
        $tableData[] = [
            'title' => $r['table_title'],
            'columns' => json_decode($r['columns_json'], true) ?: [],
            'rows' => json_decode($r['rows_json'], true) ?: [],
            'sort_order' => (int)$r['sort_order']
        ];
    }
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    csrf_check();
    $year = trim($_POST['tax_year'] ?? '');
    $title = trim($_POST['title'] ?? '');
    $description = trim($_POST['description'] ?? '');
    $sort = (int)($_POST['sort_order'] ?? 0);
    $published = isset($_POST['is_published']) ? 1 : 0;
    $tables = json_decode($_POST['tables_json'] ?? '', true);

    $valid = $year !== '' && $title !== '' && is_array($tables) && count($tables) > 0;
    if ($valid) {
        foreach ($tables as $t) {
            if (!is_array($t) || trim((string)($t['title'] ?? '')) === '' ||
                !isset($t['columns'], $t['rows']) || !is_array($t['columns']) ||
                !is_array($t['rows']) || count($t['columns']) === 0) {
                $valid = false;
                break;
            }
            foreach ($t['rows'] as $row) {
                if (!is_array($row) || count($row) !== count($t['columns'])) {
                    $valid = false;
                    break 2;
                }
            }
        }
    }

    if (!$valid) {
        flash('করবর্ষ, শিরোনাম এবং প্রতিটি টেবিলের সঠিক তথ্য দিন। অন্তত একটি কলাম থাকতে হবে।', 'danger');
        header('Location: manage_references.php?type='.$type.($id ? '&id='.$id : ''));
        exit;
    }

    $conn->begin_transaction();
    try {
        if ($id) {
            $s = $conn->prepare('UPDATE reference_sets SET tax_year=?,title=?,description=?,sort_order=?,is_published=?,version=version+1 WHERE id=? AND module_type=?');
            $s->bind_param('sssiiis', $year, $title, $description, $sort, $published, $id, $type);
            $s->execute();

            $s = $conn->prepare('DELETE FROM reference_tables WHERE reference_set_id=?');
            $s->bind_param('i', $id);
            $s->execute();
        } else {
            $s = $conn->prepare('INSERT INTO reference_sets(module_type,tax_year,title,description,sort_order,is_published) VALUES(?,?,?,?,?,?)');
            $s->bind_param('ssssii', $type, $year, $title, $description, $sort, $published);
            $s->execute();
            $id = (int)$conn->insert_id;
        }

        $s = $conn->prepare('INSERT INTO reference_tables(reference_set_id,table_title,columns_json,rows_json,sort_order) VALUES(?,?,?,?,?)');
        foreach ($tables as $i => $t) {
            $tableTitle = trim((string)$t['title']);
            $columnsJson = json_encode(array_values($t['columns']), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
            $rowsJson = json_encode(array_values($t['rows']), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
            $tableSort = (int)($t['sort_order'] ?? $i);
            $s->bind_param('isssi', $id, $tableTitle, $columnsJson, $rowsJson, $tableSort);
            $s->execute();
        }

        $conn->commit();
        flash('তথ্য সংরক্ষিত হয়েছে। অ্যাপে পাঠাতে Dashboard থেকে Publish Update চাপুন।', 'success');
        header('Location: manage_references.php?type='.$type);
        exit;
    } catch (Throwable $e) {
        $conn->rollback();
        flash('সংরক্ষণ ব্যর্থ হয়েছে। Database configuration ও migration পরীক্ষা করুন।', 'danger');
    }
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $year = $_POST['tax_year'] ?? '';
    $title = $_POST['title'] ?? '';
    $description = $_POST['description'] ?? '';
    $sort = (int)($_POST['sort_order'] ?? 0);
    $published = isset($_POST['is_published']);
    $tableData = json_decode($_POST['tables_json'] ?? '', true) ?: [];
} else {
    $year = $record['tax_year'] ?? '';
    $title = $record['title'] ?? '';
    $description = $record['description'] ?? '';
    $sort = (int)($record['sort_order'] ?? 0);
    $published = !empty($record['is_published']);
}

if (!$tableData) {
    $tableData = [[
        'title' => 'মূল টেবিল',
        'columns' => ['বিবরণ', 'হার'],
        'rows' => [['সাধারণ হার', 'প্রযোজ্য হার']],
        'sort_order' => 0
    ]];
}

$list = $conn->prepare('SELECT id,tax_year,title,is_published,version,updated_at FROM reference_sets WHERE module_type=? ORDER BY tax_year DESC,sort_order,id');
$list->bind_param('s', $type);
$list->execute();
$rows = $list->get_result();
$initialTables = json_encode($tableData, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_HEX_TAG | JSON_HEX_APOS | JSON_HEX_AMP | JSON_HEX_QUOT);
?>
<!doctype html>
<html lang="bn">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title><?= $type === 'tax_rate' ? 'কর হার' : ($type === 'audit' ? 'অডিট তালিকা' : 'সারচার্জ') ?> ম্যানেজমেন্ট</title>
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<style>
.table-editor th,.table-editor td{min-width:145px;vertical-align:middle}
.table-editor .cell-input{min-width:130px}
.table-card{border-left:4px solid #0d6efd}
.action-row{display:flex;gap:.5rem;flex-wrap:wrap}
</style>
</head>
<body class="bg-light">
<main class="container py-4">
<a href="index.php">← Dashboard</a>
<h3 class="mt-3"><?= $type === 'tax_rate' ? 'কর হার' : ($type === 'audit' ? 'অডিট তালিকা' : 'সারচার্জ') ?> ম্যানেজমেন্ট</h3>
<?php show_flash(); ?>

<div class="card mb-4">
<div class="card-body">
<h5><?= $id ? 'তথ্য সম্পাদনা' : 'নতুন করবর্ষ যোগ করুন' ?></h5>
<form method="post" id="referenceForm">
<input type="hidden" name="csrf" value="<?= h(csrf_token()) ?>">
<input type="hidden" name="tables_json" id="tables_json">

<div class="row g-3">
<div class="col-md-4">
<label class="form-label">করবর্ষ</label>
<input class="form-control" name="tax_year" value="<?= h($year) ?>" placeholder="2026-27" required>
</div>
<div class="col-md-8">
<label class="form-label">শিরোনাম</label>
<input class="form-control" name="title" value="<?= h($title) ?>" placeholder="ব্যক্তি করদাতার কর হার" required>
</div>
<div class="col-12">
<label class="form-label">বিবরণ</label>
<textarea class="form-control" name="description" rows="2"><?= h($description) ?></textarea>
</div>
<div class="col-md-3">
<label class="form-label">ক্রম</label>
<input class="form-control" type="number" name="sort_order" value="<?= $sort ?>">
</div>
<div class="col-md-9 d-flex align-items-end">
<div class="form-check mb-2">
<input class="form-check-input" type="checkbox" name="is_published" id="is_published" <?= $published ? 'checked' : '' ?>>
<label class="form-check-label" for="is_published">Published (অ্যাপে দেখান)</label>
</div>
</div>
</div>

<hr>
<div class="d-flex justify-content-between align-items-center flex-wrap gap-2 mb-3">
<h5 class="mb-0">টেবিলের তথ্য</h5>
<button type="button" class="btn btn-outline-primary" id="addTable">+ নতুন টেবিল যোগ করুন</button>
</div>
<div class="alert alert-info py-2">নিচের ঘরগুলোতে সরাসরি তথ্য লিখুন। প্রতিটি টেবিলে প্রয়োজনমতো কলাম ও সারি যোগ বা বাদ দিতে পারবেন।</div>
<div id="tablesEditor"></div>

<div class="action-row mt-4">
<button type="submit" class="btn btn-primary">তথ্য সংরক্ষণ করুন</button>
<?php if ($id): ?><a class="btn btn-secondary" href="manage_references.php?type=<?= h($type) ?>">Cancel</a><?php endif; ?>
</div>
</form>
</div>
</div>

<div class="card">
<div class="card-body">
<h5>সংরক্ষিত করবর্ষ</h5>
<div class="table-responsive">
<table class="table table-sm table-bordered align-middle">
<thead><tr><th>বর্ষ</th><th>শিরোনাম</th><th>অবস্থা</th><th>Version</th><th>Action</th></tr></thead>
<tbody>
<?php while ($r = $rows->fetch_assoc()): ?>
<tr>
<td><?= h($r['tax_year']) ?></td>
<td><?= h($r['title']) ?></td>
<td><?= $r['is_published'] ? '<span class="badge text-bg-success">Published</span>' : '<span class="badge text-bg-secondary">Draft</span>' ?></td>
<td><?= (int)$r['version'] ?></td>
<td><a class="btn btn-sm btn-outline-primary" href="?type=<?= h($type) ?>&id=<?= (int)$r['id'] ?>">Edit</a></td>
</tr>
<?php endwhile; ?>
</tbody>
</table>
</div>
</div>
</div>
</main>

<script>
const initialTables = <?= $initialTables ?: '[]' ?>;
let tables = Array.isArray(initialTables) ? initialTables : [];

function esc(value) {
    return String(value ?? '').replace(/[&<>"']/g, ch => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#039;'}[ch]));
}
function normalizeTable(t) {
    const columns = Array.isArray(t.columns) && t.columns.length ? t.columns : ['বিবরণ'];
    const rows = Array.isArray(t.rows) ? t.rows : [];
    return {
        title: String(t.title || 'নতুন টেবিল'),
        columns: columns.map(v => String(v ?? '')),
        rows: rows.map(row => columns.map((_, i) => String(Array.isArray(row) ? (row[i] ?? '') : ''))),
        sort_order: Number(t.sort_order || 0)
    };
}
tables = tables.map(normalizeTable);

function renderTables() {
    const root = document.getElementById('tablesEditor');
    root.innerHTML = '';
    tables.forEach((table, ti) => {
        const card = document.createElement('div');
        card.className = 'card table-card mb-3';
        const head = document.createElement('div');
        head.className = 'card-header d-flex justify-content-between align-items-center flex-wrap gap-2';
        head.innerHTML = '<strong>টেবিল ' + (ti + 1) + '</strong><button type="button" class="btn btn-sm btn-outline-danger">টেবিল বাদ দিন</button>';
        head.querySelector('button').addEventListener('click', () => {
            if (tables.length === 1) { alert('কমপক্ষে একটি টেবিল রাখতে হবে।'); return; }
            tables.splice(ti, 1); renderTables();
        });
        card.appendChild(head);

        const body = document.createElement('div');
        body.className = 'card-body';
        body.innerHTML = '<label class="form-label">টেবিলের শিরোনাম</label><input class="form-control mb-3" value="' + esc(table.title) + '">';
        body.querySelector('input').addEventListener('input', e => tables[ti].title = e.target.value);

        const tools = document.createElement('div');
        tools.className = 'action-row mb-2';
        const addCol = document.createElement('button');
        addCol.type = 'button'; addCol.className = 'btn btn-sm btn-outline-primary'; addCol.textContent = '+ কলাম যোগ';
        addCol.addEventListener('click', () => {
            tables[ti].columns.push('নতুন কলাম');
            tables[ti].rows.forEach(row => row.push(''));
            renderTables();
        });
        const addRow = document.createElement('button');
        addRow.type = 'button'; addRow.className = 'btn btn-sm btn-outline-success'; addRow.textContent = '+ সারি যোগ';
        addRow.addEventListener('click', () => {
            tables[ti].rows.push(tables[ti].columns.map(() => ''));
            renderTables();
        });
        tools.append(addCol, addRow);
        body.appendChild(tools);

        const wrap = document.createElement('div');
        wrap.className = 'table-responsive';
        const tbl = document.createElement('table');
        tbl.className = 'table table-bordered table-editor';
        const thead = document.createElement('thead');
        const hr = document.createElement('tr');
        table.columns.forEach((col, ci) => {
            const th = document.createElement('th');
            th.innerHTML = '<input class="form-control form-control-sm" aria-label="কলামের নাম" value="' + esc(col) + '"><button type="button" class="btn btn-link btn-sm text-danger p-0 mt-1">কলাম বাদ</button>';
            th.querySelector('input').addEventListener('input', e => tables[ti].columns[ci] = e.target.value);
            th.querySelector('button').addEventListener('click', () => {
                if (tables[ti].columns.length === 1) { alert('কমপক্ষে একটি কলাম রাখতে হবে।'); return; }
                tables[ti].columns.splice(ci, 1);
                tables[ti].rows.forEach(row => row.splice(ci, 1));
                renderTables();
            });
            hr.appendChild(th);
        });
        const actionTh = document.createElement('th'); actionTh.textContent = 'সারি'; hr.appendChild(actionTh);
        thead.appendChild(hr); tbl.appendChild(thead);

        const tbody = document.createElement('tbody');
        table.rows.forEach((row, ri) => {
            const tr = document.createElement('tr');
            table.columns.forEach((col, ci) => {
                const td = document.createElement('td');
                const input = document.createElement('input');
                input.type = 'text'; input.className = 'form-control form-control-sm cell-input';
                input.value = row[ci] ?? ''; input.setAttribute('aria-label', col || ('কলাম ' + (ci + 1)));
                input.addEventListener('input', e => tables[ti].rows[ri][ci] = e.target.value);
                td.appendChild(input); tr.appendChild(td);
            });
            const actionTd = document.createElement('td');
            const del = document.createElement('button');
            del.type = 'button'; del.className = 'btn btn-sm btn-outline-danger'; del.textContent = 'বাদ';
            del.addEventListener('click', () => { tables[ti].rows.splice(ri, 1); renderTables(); });
            actionTd.appendChild(del); tr.appendChild(actionTd); tbody.appendChild(tr);
        });
        tbl.appendChild(tbody); wrap.appendChild(tbl); body.appendChild(wrap);
        card.appendChild(body); root.appendChild(card);
    });
}

document.getElementById('addTable').addEventListener('click', () => {
    tables.push({title:'নতুন টেবিল', columns:['বিবরণ','মান'], rows:[['','']], sort_order:tables.length});
    renderTables();
});
document.getElementById('referenceForm').addEventListener('submit', event => {
    if (!tables.length || tables.some(t => !t.title.trim() || !t.columns.length)) {
        event.preventDefault(); alert('প্রতিটি টেবিলের শিরোনাম ও অন্তত একটি কলাম দিন।'); return;
    }
    document.getElementById('tables_json').value = JSON.stringify(tables);
});
renderTables();
</script>
</body>
</html>