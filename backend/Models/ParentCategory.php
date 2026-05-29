<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ParentCategory extends Model
{
    protected $table = 'parents_categories';

    protected $fillable = [
        'parent_category_id',
        'child_category_id',
    ];

    public function parentCategory()
    {
        return $this->belongsTo(Category::class, 'parent_category_id');
    }
    public function childCategory()
    {
        return $this->belongsTo(Category::class, 'child_category_id');
    }
}
