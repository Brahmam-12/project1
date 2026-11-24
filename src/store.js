// In-memory task store. Deliberately no database: this project is about the PIPELINE,
// not the data layer. (Restarting the pod empties the list - that is expected here.)

function createStore() {
  const tasks = new Map();
  let nextId = 1;

  return {
    list() {
      return [...tasks.values()];
    },
    get(id) {
      return tasks.get(id) ?? null;
    },
    create(title) {
      const task = { id: nextId++, title, done: false, createdAt: new Date().toISOString() };
      tasks.set(task.id, task);
      return task;
    },
    update(id, changes) {
      const task = tasks.get(id);
      if (!task) return null;
      Object.assign(task, changes);
      return task;
    },
    remove(id) {
      return tasks.delete(id);
    },
  };
}

module.exports = { createStore };
